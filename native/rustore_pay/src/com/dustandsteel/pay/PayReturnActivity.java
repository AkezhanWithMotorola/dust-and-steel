package com.dustandsteel.pay;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;

/** A banking app opens this by the game's link after a payment: it passes the answer on and shows the game. */
public class PayReturnActivity extends Activity {
	@Override protected void onCreate(Bundle saved) {
		super.onCreate(saved);
		if (saved == null) DustPay.back(getIntent());
		if (isTaskRoot()) {
			Intent game = getPackageManager().getLaunchIntentForPackage(getPackageName());
			if (game != null) startActivity(game);
		}
		finish();
	}
}
