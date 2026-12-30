package com.example.metrocity;

import android.app.Activity;
import android.view.ViewGroup;
import android.webkit.*;

// YouTube inside the in-game tablet; never leaves the app
public class Web {
	private static WebView view;

	// the page keeps one size (baseW x baseH) and is only scaled, so the video never restarts
	public static void show(final Activity a, final int x, final int y, final int w, final int h,
			final int baseW, final int baseH, final boolean small) {
		a.runOnUiThread(() -> {
			if (view == null) {
				view = new WebView(a);
				WebSettings s = view.getSettings();
				s.setJavaScriptEnabled(true);
				s.setDomStorageEnabled(true);
				s.setMediaPlaybackRequiresUserGesture(false);
				s.setUserAgentString("Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36");
				CookieManager.getInstance().setAcceptCookie(true);
				CookieManager.getInstance().setAcceptThirdPartyCookies(view, true);
				view.setWebChromeClient(new WebChromeClient());
				view.setWebViewClient(new WebViewClient() {
					@Override
					public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
						String scheme = r.getUrl().getScheme();
						return scheme == null || !scheme.startsWith("http");
					}
				});
				((ViewGroup) a.getWindow().getDecorView()).addView(view, baseW, baseH);
				view.loadUrl("https://m.youtube.com");
			}
			float scale = Math.min((float) w / view.getLayoutParams().width, (float) h / view.getLayoutParams().height);
			view.setPivotX(0f);
			view.setPivotY(0f);
			view.setScaleX(scale);
			view.setScaleY(scale);
			view.setX(x + (w - view.getLayoutParams().width * scale) / 2f);
			view.setY(y + (h - view.getLayoutParams().height * scale) / 2f);
			// on the small screen hide YouTube's top bar so the video is bigger
			view.evaluateJavascript("(function(){if(!window.__keep){window.__keep=1;var t=0;"
				+ "document.addEventListener('touchstart',function(){t=Date.now();},true);"
				+ "document.addEventListener('pause',function(e){var v=e.target;"
				+ "if(Date.now()-t>1500&&!v.ended)setTimeout(function(){v.play();},300);},true);}})()", null);
			view.evaluateJavascript("(function(){var s=document.getElementById('pip');"
				+ "if(!s){s=document.createElement('style');s.id='pip';document.head.appendChild(s);}"
				+ "s.textContent='" + (small ? "ytm-mobile-topbar-renderer,#header-bar{display:none!important}" : "") + "';})()", null);
		});
	}
}
