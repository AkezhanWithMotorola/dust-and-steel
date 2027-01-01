package com.dustandsteel.pay;

import androidx.annotation.NonNull;
import dev.hyo.godotiap.GodotIap;
import java.util.HashSet;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.GodotPluginRegistry;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Between scripts/shop.gd and OpenIAP's own plugin (dev.hyo.godotiap.GodotIap, Google Play Billing).
 * That plugin's calls wait for the store, and Godot would stand still meanwhile: here they run one after another on
 * a thread of their own and answer by signals. The purchase itself is reported by GodotIap's signals.
 */
public class DustPay extends GodotPlugin {
	private final ExecutorService line = Executors.newSingleThreadExecutor();

	public DustPay(Godot godot) { super(godot); }

	@NonNull @Override public String getPluginName() { return "DustPay"; }

	@NonNull @Override public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> s = new HashSet<>();
		s.add(new SignalInfo("product", String.class, String.class));   // id, price with its currency
		s.add(new SignalInfo("owned", String.class, Boolean.class));    // the store's own list for this account
		s.add(new SignalInfo("failed", String.class, String.class));    // what was asked, why it failed
		return s;
	}

	private static GodotIap iap() throws Exception {
		GodotPlugin p = GodotPluginRegistry.getPluginRegistry().getPlugin("GodotIap");
		if (!(p instanceof GodotIap)) throw new Exception("GodotIap is missing");
		return (GodotIap) p;
	}

	private interface Job { void run(GodotIap iap) throws Exception; }

	private void later(final String what, final Job job) {
		line.execute(() -> {
			try {
				GodotIap iap = iap();
				if (!iap.initConnection()) throw new Exception("no connection to the store: " + iap.getLastInitError());
				job.run(iap);
			} catch (Throwable e) { emitSignal("failed", what, String.valueOf(e.getMessage())); }
		});
	}

	private static JSONObject good(String answer) throws Exception {
		JSONObject a = new JSONObject(answer);
		if (!a.optBoolean("success", false)) throw new Exception(a.optString("code") + " " + a.optString("error"));
		return a;
	}

	/** Asks for the price and for what this account owns. */
	@UsedByGodot public void refresh(final String id) {
		later("owned", iap -> {
			JSONArray list = good(iap.getAvailablePurchasesResult()).getJSONArray("purchases");
			boolean yes = false;
			for (int i = 0; i < list.length(); i++) {
				JSONObject p = list.getJSONObject(i);
				if (!id.equals(p.optString("productId")) || !"purchased".equals(p.optString("purchaseState"))) continue;
				yes = true;
				confirm(iap, p);
			}
			emitSignal("owned", id, yes);
		});
		later("product", iap -> {
			String ask = new JSONObject().put("type", "in-app").put("skus", new JSONArray().put(id)).toString();
			JSONArray list = good(iap.fetchProducts(ask)).getJSONArray("products");
			for (int i = 0; i < list.length(); i++) {
				JSONObject p = list.getJSONObject(i);
				if (id.equals(p.optString("id"))) emitSignal("product", id, p.optString("displayPrice"));
			}
		});
	}

	/** Google returns the money for a purchase the game has not confirmed within three days. */
	private static void confirm(GodotIap iap, JSONObject p) throws Exception {
		if (p.optBoolean("isAcknowledgedAndroid", false)) return;
		good(iap.acknowledgePurchaseAndroid(p.getString("purchaseToken")));
	}

	@UsedByGodot public void finish(final String purchase) {
		later("finish", iap -> confirm(iap, new JSONObject(purchase)));
	}

	@UsedByGodot public void buy(final String id) {
		later("buy", iap -> {
			String ask = new JSONObject().put("type", "in-app").put("skus", new JSONArray().put(id)).toString();
			JSONObject a = new JSONObject(iap.requestPurchase(ask));
			if (!a.optBoolean("success", false) && !"pending".equals(a.optString("status")))
				throw new Exception(a.optString("code") + " " + a.optString("error"));
		});
	}
}
