package com.example.metrocity;

// Godot 4 (v2) Android plugin: real YouTube (WebView) drawn on top of the game.
//
// Why a plugin: Godot 4 APK exports have no WebView / in-app browser node.
// A plain Java class (the old Web.java) is dead code - GDScript can only reach
// Java through Engine.get_singleton("Web"), which needs:
//   1) this class extends GodotPlugin and exposes @UsedByGodot methods
//   2) <application> in AndroidManifest contains:
//        <meta-data android:name="org.godotengine.plugin.v2.Web"
//                   android:value="com.example.metrocity.Web" />
//   3) Gradle build enabled on the Android export preset
// Then in GDScript:
//    if Engine.has_singleton("Web"):
//        Engine.get_singleton("Web").show(x, y, w, h, true, videoId, true)

import android.app.Activity;
import android.view.ViewGroup;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

public class Web extends GodotPlugin {
	private WebView view;

	public Web(Godot godot) {
		super(godot);
	}

	@Override
	public String getPluginName() {
		return "Web";
	}

	@UsedByGodot
	public void show(final int x, final int y, final int w, final int h,
			final boolean videoOnly, final String videoId, final boolean play) {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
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
						String scheme = r.getUrl().getScheme();
						return scheme == null || !scheme.startsWith("http");
					}
				});
				view.setBackgroundColor(0xFF000000);
				ViewGroup root = (ViewGroup) a.getWindow().getDecorView();
				root.addView(view, new ViewGroup.LayoutParams(w, h));
			}
			if (view.getParent() == null) {
				ViewGroup root = (ViewGroup) a.getWindow().getDecorView();
				root.addView(view, new ViewGroup.LayoutParams(w, h));
			}
			view.setVisibility(WebView.VISIBLE);
			view.setX(x);
			view.setY(y);
			ViewGroup.LayoutParams lp = view.getLayoutParams();
			lp.width = w;
			lp.height = h;
			view.setLayoutParams(lp);
			String url = "https://www.youtube.com/embed/" + videoId
					+ "?playsinline=1&rel=0&autoplay=" + (play ? "1" : "0");
			String cur = view.getUrl();
			if (cur == null || !cur.startsWith(url)) {
				view.loadUrl(url);
			}
			view.evaluateJavascript("(function(){var s=document.getElementById('mc');"
					+ "if(!s){s=document.createElement('style');s.id='mc';document.head.appendChild(s);}"
					+ "s.textContent='html,body{margin:0;background:#000;overflow:hidden}"
					+ "video{width:100vw!important;height:100vh!important;object-fit:contain!important}';})()", null);
		});
	}

	@UsedByGodot
	public void hide() {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(() -> {
			if (view != null) {
				view.setVisibility(WebView.GONE);
			}
		});
	}

	@UsedByGodot
	public void close() {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(() -> {
			if (view != null) {
				ViewGroup parent = (ViewGroup) view.getParent();
				if (parent != null) {
					parent.removeView(view);
				}
				view.destroy();
				view = null;
			}
		});
	}
}
