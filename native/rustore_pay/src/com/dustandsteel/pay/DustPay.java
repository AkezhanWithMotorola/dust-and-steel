package com.dustandsteel.pay;

import android.app.Activity;
import android.content.Intent;
import androidx.annotation.NonNull;
import java.util.Collections;
import java.util.HashSet;
import java.util.Set;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import ru.rustore.sdk.pay.RuStorePayClient;
import ru.rustore.sdk.pay.model.*;

/** The bridge between scripts/shop.gd and the RuStore Pay SDK: one non-consumable product, one-step payment. */
public class DustPay extends GodotPlugin {
	public DustPay(Godot godot) { super(godot); }

	@NonNull @Override public String getPluginName() { return "DustPay"; }

	@NonNull @Override public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> s = new HashSet<>();
		s.add(new SignalInfo("product", String.class, String.class));   // id, price with its currency
		s.add(new SignalInfo("owned", String.class, Boolean.class));    // what RuStore knows for sure
		s.add(new SignalInfo("bought", String.class));
		s.add(new SignalInfo("cancelled"));
		s.add(new SignalInfo("failed", String.class));
		return s;
	}

	/** Asks for the price and for the purchases of this account. */
	@UsedByGodot public void refresh(final String id) {
		final Activity a = getActivity();
		if (a == null) return;
		a.runOnUiThread(() -> {
			try {
				RuStorePayClient.Companion.getInstance().getProductInteractor()
					.getProducts(Collections.singletonList(new ProductId(id)))
					.addOnSuccessListener(list -> {
						for (Product p : list)
							if (p.getProductId().getValue().equals(id)) emitSignal("product", id, p.getAmountLabel().getValue());
					})
					.addOnFailureListener(e -> emitSignal("failed", String.valueOf(e)));
				owned(id);
			} catch (Throwable e) { emitSignal("failed", String.valueOf(e)); }
		});
	}

	/**
	 * Paid: yes. Refunded and not paid again: no. Nothing found: no answer, because the player may simply not be
	 * signed in to RuStore, and a paid purchase must not be lost to that.
	 */
	private void owned(final String id) {
		RuStorePayClient.Companion.getInstance().getPurchaseInteractor().getPurchases(null, null, null)
			.addOnSuccessListener(list -> {
				boolean paid = false, refunded = false;
				for (Purchase p : list) {
					if (!(p instanceof ProductPurchase)) continue;
					ProductPurchase q = (ProductPurchase) p;
					if (!q.getProductId().getValue().equals(id)) continue;
					if (q.getStatus() == ProductPurchaseStatus.CONFIRMED || q.getStatus() == ProductPurchaseStatus.PAID) paid = true;
					if (q.getStatus() == ProductPurchaseStatus.REFUNDED) refunded = true;
				}
				if (paid || refunded) emitSignal("owned", id, paid);
			})
			.addOnFailureListener(e -> emitSignal("failed", String.valueOf(e)));
	}

	@UsedByGodot public void buy(final String id) {
		final Activity a = getActivity();
		if (a == null) { emitSignal("failed", "no activity"); return; }
		a.runOnUiThread(() -> {
			try {
				RuStorePayClient.Companion.getInstance().getPurchaseInteractor()
					.purchase(new ProductPurchaseParams(new ProductId(id), null, null, null, null, null),
							PreferredPurchaseType.ONE_STEP, SdkTheme.DARK, null)
					.addOnSuccessListener(r -> emitSignal("bought", id))
					.addOnFailureListener(e -> {
						if (e instanceof RuStorePaymentException.ProductPurchaseCancelled) emitSignal("cancelled");
						else emitSignal("failed", String.valueOf(e));
						owned(id);   // the sheet may close before the bank answers, or the product is owned already
					});
			} catch (Throwable e) { emitSignal("failed", String.valueOf(e)); }
		});
	}

	static void back(Intent intent) {
		RuStorePayClient.Companion.getInstance().getIntentInteractor().proceedIntent(intent, SdkTheme.DARK);
	}
}
