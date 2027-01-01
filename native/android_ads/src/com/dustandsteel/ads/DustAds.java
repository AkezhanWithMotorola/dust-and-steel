package com.dustandsteel.ads;

import android.app.Activity;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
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
 * The bridge between scripts/ads.gd and the Yandex Mobile Ads SDK (Yandex Advertising Network).
 * kind: "interstitial" or "rewarded". The SDK is used on the main thread only.
 */
public class DustAds extends GodotPlugin {
	private InterstitialAdLoader interLoader;
	private RewardedAdLoader rewardLoader;
	private InterstitialAd inter;
	private RewardedAd reward;

	public DustAds(Godot godot) { super(godot); }

	@NonNull @Override public String getPluginName() { return "DustAds"; }

	@NonNull @Override public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> s = new HashSet<>();
		s.add(new SignalInfo("ready"));
		s.add(new SignalInfo("loaded", String.class));
		s.add(new SignalInfo("failed", String.class, String.class));   // did not load or did not show
		s.add(new SignalInfo("shown", String.class));
		s.add(new SignalInfo("rewarded"));
		s.add(new SignalInfo("closed", String.class));
		return s;
	}

	/** consent: the player agreed to personalised ads. Nothing is sent before this call. */
	@UsedByGodot public void start(final boolean consent, final boolean logs) {
		final Activity a = getActivity();
		if (a == null) return;
		a.runOnUiThread(() -> {
			YandexAds.setUserConsent(consent);
			YandexAds.setLocationTracking(false);
			YandexAds.enableLogging(logs);
			YandexAds.initialize(a, () -> emitSignal("ready"));
		});
	}

	@UsedByGodot public void load(final String kind, final String unit) {
		final Activity a = getActivity();
		if (a == null) return;
		a.runOnUiThread(() -> {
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
}
