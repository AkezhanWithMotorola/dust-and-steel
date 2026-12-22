// The game's sound stage: every sound is a voice standing somewhere on the arena, heard by a head in the middle of
// the screen. Built on the Amplitude Audio SDK (Apache-2.0, https://github.com/AmplitudeAudio/sdk): its HRIR sphere,
// its summing FFT convolver and its reverb model. The device stays Godot's: this is an AudioStream.
#pragma once
#include <atomic>
#include <memory>
#include <mutex>
#include <vector>

#include <DSP/SummingStereoConvolver.h>
#include <HRTF/HRIRSphere.h>
#include <Utils/Freeverb/ReverbModel.h>

#include <godot_cpp/classes/audio_frame.hpp>
#include <godot_cpp/classes/audio_stream.hpp>
#include <godot_cpp/classes/audio_stream_playback.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>

namespace dust {

struct Sound {
	std::vector<float> pcm;
	int rate = 22050;
	bool loop = false;
};

class AmplitudeSpace : public godot::AudioStream {
	GDCLASS(AmplitudeSpace, godot::AudioStream)

public:
	static constexpr int VOICES = 24;
	// Fixed directions from left to right. A voice stands between two of them, so a moving fighter never switches
	// filters and the cost does not grow with the number of voices.
	static constexpr int DIRS = 15;
	static constexpr float SPAN = 84.0f; // degrees to each side
	static constexpr int BLOCK = 128;

	bool load_sphere(const godot::PackedByteArray &data);
	int add_sound(const godot::PackedByteArray &pcm16, int rate, bool loop);
	int64_t play(int sound, float azimuth, float gain);
	void place(int64_t voice, float azimuth, float gain);
	void stop(int64_t voice);
	bool is_playing(int64_t voice) const;
	void set_room(float size, float damp, float wet);
	void set_headphones(bool on);
	godot::PackedVector2Array render(int frames); // tests: mixes without a sound device

	godot::Ref<godot::AudioStreamPlayback> _instantiate_playback() const override;
	godot::String _get_stream_name() const override { return "Amplitude"; }
	double _get_length() const override { return 0.0; }
	bool _is_monophonic() const override { return true; }

	void mix(godot::AudioFrame *out, int frames);

protected:
	static void _bind_methods();

private:
	struct Voice {
		std::atomic<int64_t> id{ 0 }; // 0: free
		std::shared_ptr<const Sound> sound;
		double at = 0.0;
		std::atomic<float> az{ 0.0f }, gain{ 0.0f };
		float az_now = 0.0f, gain_now = 0.0f;
		std::atomic<bool> ending{ false };
	};
	void prepare(float rate);
	void block(int n, float rate);

	std::vector<std::shared_ptr<const Sound>> sounds;
	Voice voices[VOICES];
	int64_t next_id = 0;
	std::mutex lock; // held for a moment by play(); the audio thread holds it for a block
	SparkyStudios::Audio::Amplitude::SummingStereoConvolver conv;
	std::vector<std::vector<float>> ir_l, ir_r;
	int ir_rate = 0;
	float ready_rate = 0.0f;
	std::unique_ptr<Freeverb::ReverbModel> reverb;
	alignas(64) float bus[DIRS][BLOCK];
	alignas(64) float send[BLOCK], dry_l[BLOCK], dry_r[BLOCK], wet_l[BLOCK], wet_r[BLOCK];
	std::atomic<float> room{ .3f }, damp{ .5f }, wet{ .1f };
	std::atomic<bool> headphones{ true };
	float limit = 1.0f;
	float hp_l = 0.0f, hp_r = 0.0f;
};

class AmplitudeSpacePlayback : public godot::AudioStreamPlayback {
	GDCLASS(AmplitudeSpacePlayback, godot::AudioStreamPlayback)

public:
	godot::Ref<AmplitudeSpace> space;
	bool playing = false;
	void _start(double) override { playing = true; }
	void _stop() override { playing = false; }
	bool _is_playing() const override { return playing; }
	int32_t _get_loop_count() const override { return 0; }
	double _get_playback_position() const override { return 0.0; }
	void _seek(double) override {}
	int32_t _mix(godot::AudioFrame *out, float rate_scale, int32_t frames) override;

protected:
	static void _bind_methods() {}
};

} // namespace dust
