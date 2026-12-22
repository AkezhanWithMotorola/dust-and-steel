#include "space.h"

#include <cmath>
#include <cstring>
#include <map>

#include <SparkyStudios/Audio/Amplitude/Core/Memory.h>
#include <SparkyStudios/Audio/Amplitude/IO/FileSystem.h>
#include <SparkyStudios/Audio/Amplitude/IO/MemoryFile.h>

#include <godot_cpp/classes/audio_server.hpp>
#include <godot_cpp/core/class_db.hpp>

using namespace godot;
namespace am = SparkyStudios::Audio::Amplitude;

namespace dust {

namespace {
constexpr float PI_F = 3.14159265f;
// The SDK reads its files through a FileSystem; ours holds the one file Godot has already read from the pack.
class OneFile final : public am::FileSystem {
public:
	explicit OneFile(const PackedByteArray &d) : data(d) {}
	void SetBasePath(const am::AmOsString &) override {}
	const am::AmOsString &GetBasePath() const override { return base; }
	am::AmOsString ResolvePath(const am::AmOsString &p) const override { return p; }
	bool Exists(const am::AmOsString &) const override { return true; }
	bool IsDirectory(const am::AmOsString &) const override { return false; }
	am::AmOsString Join(const std::vector<am::AmOsString> &p) const override { return p.empty() ? base : p.back(); }
	std::shared_ptr<am::File> OpenFile(const am::AmOsString &, am::eFileOpenMode) const override {
		return std::make_shared<am::MemoryFile>(const_cast<uint8_t *>(data.ptr()), data.size(), false, false);
	}
	void StartOpenFileSystem() override {}
	bool TryFinalizeOpenFileSystem() override { return true; }
	void StartCloseFileSystem() override {}
	bool TryFinalizeCloseFileSystem() override { return true; }

private:
	PackedByteArray data;
	am::AmOsString base;
};

std::vector<float> resample(const std::vector<float> &x, double from, double to) {
	if (from == to) return x;
	std::vector<float> y(size_t(std::ceil(x.size() * to / from)));
	for (size_t i = 0; i < y.size(); i++) {
		const double p = i * from / to;
		const size_t k = size_t(p);
		const float f = float(p - k);
		const float a = k < x.size() ? x[k] : 0.0f, b = k + 1 < x.size() ? x[k + 1] : 0.0f;
		y[i] = (a + (b - a) * f) * float(from / to);
	}
	return y;
}
} // namespace

void AmplitudeSpace::_bind_methods() {
	ClassDB::bind_method(D_METHOD("load_sphere", "data"), &AmplitudeSpace::load_sphere);
	ClassDB::bind_method(D_METHOD("add_sound", "pcm16", "rate", "loop"), &AmplitudeSpace::add_sound);
	ClassDB::bind_method(D_METHOD("play", "sound", "azimuth", "gain"), &AmplitudeSpace::play);
	ClassDB::bind_method(D_METHOD("place", "voice", "azimuth", "gain"), &AmplitudeSpace::place);
	ClassDB::bind_method(D_METHOD("stop", "voice"), &AmplitudeSpace::stop);
	ClassDB::bind_method(D_METHOD("is_playing", "voice"), &AmplitudeSpace::is_playing);
	ClassDB::bind_method(D_METHOD("set_room", "size", "damp", "wet"), &AmplitudeSpace::set_room);
	ClassDB::bind_method(D_METHOD("set_headphones", "on"), &AmplitudeSpace::set_headphones);
	ClassDB::bind_method(D_METHOD("render", "frames"), &AmplitudeSpace::render);
}

bool AmplitudeSpace::load_sphere(const PackedByteArray &data) {
	am::HRIRSphereImpl sphere;
	sphere.SetResource(AM_OS_STRING("sphere"));
	sphere.Load(std::make_shared<OneFile>(data));
	if (!sphere.IsLoaded() || sphere.GetIRLength() > 4096) return false;
	sphere.SetSamplingMode(am::eHRIRSphereSamplingMode_NearestNeighbor);
	std::lock_guard<std::mutex> g(lock);
	ir_l.assign(DIRS, std::vector<float>(sphere.GetIRLength()));
	ir_r = ir_l;
	for (int i = 0; i < DIRS; i++) {
		// the sphere's axes: x to the front, y to the left, z up
		const float a = (-SPAN + 2.0f * SPAN * i / (DIRS - 1)) * PI_F / 180.0f;
		am::AmVector3 d{};
		d.x = std::cos(a);
		d.y = -std::sin(a);
		d.z = 0.0f;
		sphere.Sample(d, ir_l[i].data(), ir_r[i].data());
	}
	// equal energy from every side, and the same loudness as the plain mix
	double e = 0.0;
	for (int i = 0; i < DIRS; i++)
		for (size_t k = 0; k < ir_l[i].size(); k++) e += ir_l[i][k] * ir_l[i][k] + ir_r[i][k] * ir_r[i][k];
	const float k = e > 0.0 ? float(std::sqrt(DIRS / e)) : 0.0f;
	for (int i = 0; i < DIRS; i++)
		for (size_t n = 0; n < ir_l[i].size(); n++) { ir_l[i][n] *= k; ir_r[i][n] *= k; }
	ir_rate = int(sphere.GetSampleRate());
	ready_rate = 0.0f;
	return e > 0.0;
}

int AmplitudeSpace::add_sound(const PackedByteArray &pcm16, int rate, bool loop) {
	auto s = std::make_shared<Sound>();
	s->rate = rate;
	s->loop = loop;
	s->pcm.resize(pcm16.size() / 2);
	for (size_t i = 0; i < s->pcm.size(); i++) s->pcm[i] = pcm16.decode_s16(int64_t(i) * 2) / 32768.0f;
	std::lock_guard<std::mutex> g(lock);
	sounds.push_back(s);
	return int(sounds.size()) - 1;
}

int64_t AmplitudeSpace::play(int sound, float azimuth, float gain) {
	std::lock_guard<std::mutex> g(lock);
	if (sound < 0 || sound >= int(sounds.size()) || sounds[sound]->pcm.empty()) return 0;
	// a free voice, or the oldest one that is not a loop
	Voice *v = nullptr;
	for (auto &q : voices)
		if (q.id == 0) { v = &q; break; }
	if (!v)
		for (auto &q : voices)
			if (!q.sound->loop && (!v || q.id < v->id)) v = &q;
	if (!v) return 0;
	v->sound = sounds[sound];
	v->at = 0.0;
	v->az = v->az_now = azimuth;
	v->gain = v->gain_now = gain;
	v->ending = false;
	v->id = ++next_id;
	return v->id;
}

void AmplitudeSpace::place(int64_t voice, float azimuth, float gain) {
	for (auto &q : voices)
		if (voice != 0 && q.id == voice) { q.az = azimuth; q.gain = gain; }
}

void AmplitudeSpace::stop(int64_t voice) {
	for (auto &q : voices)
		if (voice != 0 && q.id == voice) q.ending = true;
}

bool AmplitudeSpace::is_playing(int64_t voice) const {
	for (auto &q : voices)
		if (voice != 0 && q.id == voice) return !q.ending;
	return false;
}

void AmplitudeSpace::set_room(float size, float d, float w) { room = size; damp = d; wet = w; }
void AmplitudeSpace::set_headphones(bool on) { headphones = on; }

void AmplitudeSpace::prepare(float rate) {
	ready_rate = rate;
	std::vector<std::shared_ptr<const am::ConvolverKernel>> l, r;
	for (size_t i = 0; i < ir_l.size(); i++) {
		const auto a = resample(ir_l[i], ir_rate, rate), b = resample(ir_r[i], ir_rate, rate);
		l.push_back(am::ConvolverKernel::Create(BLOCK, a.data(), a.size()));
		r.push_back(am::ConvolverKernel::Create(BLOCK, b.data(), b.size()));
	}
	if (!l.empty() && !conv.Init(l, r)) ir_l.clear();
	reverb = std::make_unique<Freeverb::ReverbModel>();
	reverb->SetSampleRate(uint32_t(rate));
	reverb->SetWet(1.0f);
	reverb->SetDry(0.0f);
	reverb->SetWidth(1.0f);
	reverb->Mute();
}

void AmplitudeSpace::block(int n, float rate) {
	const bool space = headphones && !ir_l.empty();
	std::memset(bus, 0, sizeof bus);
	std::memset(send, 0, sizeof send);
	std::memset(dry_l, 0, sizeof dry_l);
	std::memset(dry_r, 0, sizeof dry_r);
	const float glide = 1.0f - std::exp(-n / (rate * .02f)); // 20 ms: no zipper noise, no lag
	for (auto &v : voices) {
		if (v.id == 0) continue;
		const Sound &s = *v.sound;
		const float az0 = v.az_now, g0 = v.gain_now;
		v.az_now += (v.az - v.az_now) * glide;
		v.gain_now = v.ending ? 0.0f : v.gain_now + (v.gain - v.gain_now) * glide;
		const double step = s.rate / double(rate);
		const size_t len = s.pcm.size();
		bool done = v.ending;
		// where it stands at the start and at the end of the block
		float w0[DIRS] = {}, w1[DIRS] = {};
		for (int e = 0; e < 2; e++) {
			const float p = (std::fmin(std::fmax(e ? v.az_now : az0, -SPAN), SPAN) + SPAN) / (2.0f * SPAN) * (DIRS - 1);
			const int i = std::min(int(p), DIRS - 2);
			(e ? w1 : w0)[i] = std::cos((p - i) * PI_F * .5f);
			(e ? w1 : w0)[i + 1] = std::sin((p - i) * PI_F * .5f);
		}
		float mono[BLOCK];
		for (int i = 0; i < n; i++) {
			size_t k = size_t(v.at);
			if (k >= len) {
				if (!s.loop) { std::memset(mono + i, 0, sizeof(float) * (n - i)); done = true; break; }
				v.at -= double(len);
				k = size_t(v.at);
			}
			const float a = s.pcm[k], b = k + 1 < len ? s.pcm[k + 1] : (s.loop ? s.pcm[0] : 0.0f);
			mono[i] = (a + (b - a) * float(v.at - k)) * (g0 + (v.gain_now - g0) * i / n);
			v.at += step;
		}
		for (int i = 0; i < n; i++) send[i] += mono[i];
		if (space) {
			for (int d = 0; d < DIRS; d++) {
				if (w0[d] == 0.0f && w1[d] == 0.0f) continue;
				for (int i = 0; i < n; i++) bus[d][i] += mono[i] * (w0[d] + (w1[d] - w0[d]) * i / n);
			}
		} else {
			for (int i = 0; i < n; i++) {
				const float az = az0 + (v.az_now - az0) * i / n;
				const float p = (std::fmin(std::fmax(az / 90.0f, -1.0f), 1.0f) + 1.0f) * PI_F * .25f;
				dry_l[i] += mono[i] * std::cos(p);
				dry_r[i] += mono[i] * std::sin(p);
			}
		}
		if (done) { v.id = 0; v.sound.reset(); }
	}
	if (space) {
		const float *in[DIRS];
		for (int d = 0; d < DIRS; d++) in[d] = bus[d];
		conv.Process(in, dry_l, dry_r, n);
	}
	reverb->SetRoomSize(room);
	reverb->SetDamp(damp);
	reverb->ProcessReplace(send, send, wet_l, wet_r, n, 1);
}

void AmplitudeSpace::mix(AudioFrame *out, int frames) {
	const float rate = AudioServer::get_singleton()->get_mix_rate();
	std::lock_guard<std::mutex> g(lock);
	if (ready_rate != rate) prepare(rate);
	for (int at = 0; at < frames;) {
		const int n = std::min(BLOCK, frames - at);
		block(n, rate);
		const float w = wet;
		for (int i = 0; i < n; i++) {
			const float l = dry_l[i] + wet_l[i] * w, r = dry_r[i] + wet_r[i] * w;
			// a soft limiter: a whole combo at once stays clean instead of crackling
			const float peak = std::fmax(std::fabs(l), std::fabs(r));
			const float want = peak > .95f ? .95f / peak : 1.0f;
			limit = want < limit ? want : limit + (want - limit) * .0004f;
			out[at + i].left = l * limit;
			out[at + i].right = r * limit;
		}
		at += n;
	}
}

PackedVector2Array AmplitudeSpace::render(int frames) {
	std::vector<AudioFrame> f(frames);
	mix(f.data(), frames);
	PackedVector2Array a;
	a.resize(frames);
	for (int i = 0; i < frames; i++) a[i] = Vector2(f[i].left, f[i].right);
	return a;
}

Ref<AudioStreamPlayback> AmplitudeSpace::_instantiate_playback() const {
	Ref<AmplitudeSpacePlayback> p;
	p.instantiate();
	p->space = Ref<AmplitudeSpace>(const_cast<AmplitudeSpace *>(this));
	return p;
}

int32_t AmplitudeSpacePlayback::_mix(AudioFrame *out, float, int32_t frames) {
	if (!playing || space.is_null()) {
		std::memset(out, 0, sizeof(AudioFrame) * frames);
		return frames;
	}
	space->mix(out, frames);
	return frames;
}

} // namespace dust
