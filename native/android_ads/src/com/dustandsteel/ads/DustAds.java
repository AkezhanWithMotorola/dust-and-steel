package com.dustandsteel.ads;

import android.app.Activity;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import com.unity3d.mediation.*;
import com.unity3d.mediation.rewarded.*;
import com.yandex.mobile.ads.banner.BannerAdEventListener;
import com.yandex.mobile.ads.banner.BannerAdSize;
import com.yandex.mobile.ads.banner.BannerAdView;
import com.yandex.mobile.ads.common.AdError;
import com.yandex.mobile.ads.common.AdRequest;
import com.yandex.mobile.ads.common.AdRequestError;
import com.yandex.mobile.ads.common.ImpressionData;
import com.yandex.mobile.ads.common.YandexAds;
import com.yandex.mobile.ads.interstitial.*;
import com.yandex.mobile.ads.rewarded.*;
import java.util.HashSet;
import java.util.Set;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

/**
 * The bridge between scripts/ads.gd and two ad SDKs: Yandex Mobile Ads (Yandex Advertising Network) and Unity
 * LevelPlay (ironSource). kind: "interstitial", "rewarded" or "banner"; net: "yandex" or "levelplay".
 * The SDKs are used on the main thread only.
 */
public class DustAds extends GodotPlugin {
	private InterstitialAdLoader interLoader;
	private RewardedAdLoader rewardLoader;
	private InterstitialAd inter;
	private RewardedAd reward;
	private LevelPlayRewardedAd lpReward;
	private BannerAdView banner;
	private boolean bannerWanted = false;
	private boolean bannerLoaded = false;

	public DustAds(Godot godot) { super(godot); }

	@NonNull @Override public String getPluginName() { return "DustAds"; }

	@NonNull @Override public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> s = new HashSet<>();
		s.add(new SignalInfo("ready", String.class));
		s.add(new SignalInfo("loaded", String.class));
		s.add(new SignalInfo("failed", String.class, String.class));   // did not load or did not show
		s.add(new SignalInfo("shown", String.class));
		s.add(new SignalInfo("rewarded"));
		s.add(new SignalInfo("closed", String.class));
		s.add(new SignalInfo("banner", Integer.class));                // its height in pixels, 0 when hidden
		return s;
	}

	/** consent: the player agreed to personalised ads. Nothing is sent to a network before this call for it. */
	@UsedByGodot public void start(final String net, final String appKey, final boolean consent, final boolean logs) {
		final Activity a = getActivity();
		if (a == null) return;
		a.runOnUiThread(() -> {
			if (net.equals("levelplay")) {
				LevelPlayPrivacySettings.setGDPRConsent(consent);
				LevelPlay.setAdaptersDebug(logs);
				LevelPlay.init(a, new LevelPlayInitRequest.Builder(appKey).build(), new LevelPlayInitListener() {
					@Override public void onInitSuccess(@NonNull LevelPlayConfiguration c) { emitSignal("ready", net); }
					@Override public void onInitFailed(@NonNull LevelPlayInitError e) { emitSignal("failed", net, String.valueOf(e)); }
				});
				return;
			}
			YandexAds.setUserConsent(consent);
			YandexAds.setLocationTracking(false);
			YandexAds.enableLogging(logs);
			YandexAds.initialize(a, () -> emitSignal("ready", net));
		});
	}

	@UsedByGodot public void load(final String kind, final String net, final String unit) {
		final Activity a = getActivity();
		if (a == null) return;
		a.runOnUiThread(() -> {
			if (net.equals("levelplay")) { loadLevelPlay(kind, unit); return; }
			AdRequest q = new AdRequest.Builder(unit).build();
			if (kind.equals("rewarded")) {
				if (rewardLoader == null) rewardLoader = new RewardedAdLoader(a);
				rewardLoader.loadAd(q, new RewardedAdLoadListener() {
					@Override public void onAdLoaded(@NonNull RewardedAd ad) { reward = ad; emitSignal("loaded", kind); }
					@Override public void onAdFailedToLoad(@NonNull AdRequestError e) { emitSignal("failed", kind, e.getCode() + " " + e.getDescription()); }
				});
			} else {
				if (interLoader == null) interLoader = new InterstitialAdLoader(a);
				interLoader.loadAd(q, new InterstitialAdLoadListener() {
					@Override public void onAdLoaded(@NonNull InterstitialAd ad) { inter = ad; emitSignal("loaded", kind); }
					@Override public void onAdFailedToLoad(@NonNull AdRequestError e) { emitSignal("failed", kind, e.getCode() + " " + e.getDescription()); }
				});
			}
		});
	}

	@UsedByGodot public void show(final String kind) {
		final Activity a = getActivity();
		if (a == null) { emitSignal("failed", kind, "no activity"); return; }
		a.runOnUiThread(() -> {
			if (kind.equals("rewarded")) {
				if (lpReward != null && lpReward.isAdReady()) { lpReward.showAd(a); return; }
				final RewardedAd ad = reward;
				reward = null;
				if (ad == null) { emitSignal("failed", kind, "nothing loaded"); return; }
				ad.setAdEventListener(new RewardedAdEventListener() {
					@Override public void onAdShown() { emitSignal("shown", kind); }
					@Override public void onAdFailedToShow(@NonNull AdError e) { ad.setAdEventListener(null); emitSignal("failed", kind, String.valueOf(e.getDescription())); }
					@Override public void onAdDismissed() { ad.setAdEventListener(null); emitSignal("closed", kind); }
					@Override public void onAdClicked() {}
					@Override public void onAdImpression(@Nullable ImpressionData d) {}
					@Override public void onRewarded(@NonNull Reward r) { emitSignal("rewarded"); }
				});
				ad.show(a);
			} else {
				final InterstitialAd ad = inter;
				inter = null;
				if (ad == null) { emitSignal("failed", kind, "nothing loaded"); return; }
				ad.setAdEventListener(new InterstitialAdEventListener() {
					@Override public void onAdShown() { emitSignal("shown", kind); }
					@Override public void onAdFailedToShow(@NonNull AdError e) { ad.setAdEventListener(null); emitSignal("failed", kind, String.valueOf(e.getDescription())); }
					@Override public void onAdDismissed() { ad.setAdEventListener(null); emitSignal("closed", kind); }
					@Override public void onAdClicked() {}
					@Override public void onAdImpression(@Nullable ImpressionData d) {}
				});
				ad.show(a);
			}
		});
	}

	private void loadLevelPlay(final String kind, final String unit) {
		if (lpReward == null) {
			lpReward = new LevelPlayRewardedAd(unit);
			lpReward.setListener(new LevelPlayRewardedAdListener() {
				@Override public void onAdLoaded(@NonNull LevelPlayAdInfo i) { emitSignal("loaded", kind); }
				@Override public void onAdLoadFailed(@NonNull LevelPlayAdError e) { emitSignal("failed", kind, String.valueOf(e)); }
				@Override public void onAdDisplayed(@NonNull LevelPlayAdInfo i) { emitSignal("shown", kind); }
				@Override public void onAdDisplayFailed(@NonNull LevelPlayAdError e, @NonNull LevelPlayAdInfo i) { emitSignal("failed", kind, String.valueOf(e)); }
				@Override public void onAdRewarded(@NonNull LevelPlayReward r, @NonNull LevelPlayAdInfo i) { emitSignal("rewarded"); }
				@Override public void onAdClosed(@NonNull LevelPlayAdInfo i) { emitSignal("closed", kind); }
				@Override public void onAdClicked(@NonNull LevelPlayAdInfo i) {}
				@Override public void onAdInfoChanged(@NonNull LevelPlayAdInfo i) {}
			});
		}
		lpReward.loadAd();
	}

	/** The banner at the bottom edge. It is made once; hidden, it does not refresh. */
	@UsedByGodot public void setBanner(final String unit, final boolean on) {
		final Activity a = getActivity();
		if (a == null) return;
		a.runOnUiThread(() -> {
			bannerWanted = on;
			if (banner == null) {
				if (!on) return;
				float d = a.getResources().getDisplayMetrics().density;
				int w = Math.min((int) (a.getWindow().getDecorView().getWidth() / d), 468);
				banner = new BannerAdView(a);
				banner.setAdSize(BannerAdSize.fixed(a, Math.max(w, 320), 50));
				banner.setVisibility(View.GONE);
				banner.setBannerAdEventListener(new BannerAdEventListener() {
					@Override public void onAdLoaded() { bannerLoaded = true; placeBanner(); }
					@Override public void onAdFailedToLoad(@NonNull AdRequestError e) { emitSignal("failed", "banner", e.getCode() + " " + e.getDescription()); }
					@Override public void onAdClicked() {}
					@Override public void onImpression(@Nullable ImpressionData i) {}
				});
				a.addContentView(banner, new FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT,
						FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL));
			}
			if (on && !bannerLoaded) banner.loadAd(new AdRequest.Builder(unit).build());
			placeBanner();
		});
	}

	private void placeBanner() {
		boolean on = bannerWanted && bannerLoaded;
		banner.setVisibility(on ? View.VISIBLE : View.GONE);
		emitSignal("banner", on ? banner.getAdSize().getHeightInPixels(getActivity()) : 0);
	}

	@Override public void onMainDestroy() {
		if (banner != null) banner.destroy();
		banner = null;
		bannerLoaded = false;
	}
}
