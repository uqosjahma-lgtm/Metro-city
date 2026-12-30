package com.example.metrocity;

import android.app.Activity;
import android.view.ViewGroup;
import android.webkit.*;

// YouTube inside the in-game tablet; never leaves the app
public class Web {
	private static WebView view;

	public static void show(final Activity a, final int x, final int y, final int w, final int h, final boolean videoOnly) {
		a.runOnUiThread(() -> {
			if (view == null) {
				view = new WebView(a);
				WebSettings s = view.getSettings();
				s.setJavaScriptEnabled(true);
				s.setDomStorageEnabled(true);
				s.setMediaPlaybackRequiresUserGesture(false);
				s.setUserAgentString("Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36");
				view.setWebChromeClient(new WebChromeClient());
				view.setWebViewClient(new WebViewClient() {
					@Override
					public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
						// block intent:// and vnd.youtube:// which would open the app
						String scheme = r.getUrl().getScheme();
						return scheme == null || !scheme.startsWith("http");
					}
				});
				((ViewGroup) a.getWindow().getDecorView()).addView(view, w, h);
				view.loadUrl("https://m.youtube.com");
			}
			ViewGroup.LayoutParams lp = view.getLayoutParams();
			lp.width = w;
			lp.height = h;
			view.setLayoutParams(lp);
			// small screen: the video fills it
			view.evaluateJavascript("(function(){var s=document.getElementById('pip');"
				+ "if(!s){s=document.createElement('style');s.id='pip';document.head.appendChild(s);}"
				+ "s.textContent=" + (videoOnly ? "'video{position:fixed!important;left:0!important;top:0!important;width:100vw!important;height:100vh!important;z-index:2147483647!important;object-fit:contain;background:#000}'" : "''") + ";})()", null);
			view.setX(x);
			view.setY(y);
		});
	}

	// moved off-screen instead of destroyed, so the sound keeps playing
	public static void hide(final Activity a) {
		a.runOnUiThread(() -> {
			if (view != null) view.setX(-100000f);
		});
	}
}
