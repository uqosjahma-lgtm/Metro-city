package com.example.metrocity;

// Godot 4 (v2) Android plugin: real YouTube (WebView) + GPS map on top of the game.
//
// Why a plugin: Godot 4 APK exports have no WebView / in-app browser node and no
// device-GPS API. A plain Java class is dead code - GDScript can only reach Java
// through Engine.get_singleton("Web"), which needs:
//   1) this class extends GodotPlugin and exposes @UsedByGodot methods
//   2) <application> in the generated AndroidManifest.xml contains:
//        <meta-data android:name="org.godotengine.plugin.v2.Web"
//                   android:value="com.example.metrocity.Web" />
//      (addons/android_web_plugin/plugin.gd injects it at export time)
//   3) Gradle build enabled on the Android export preset
// Then in GDScript:
//    if Engine.has_singleton("Web"):
//        Engine.get_singleton("Web").showYouTube(x, y, w, h)
//        Engine.get_singleton("Web").showMap(x, y, w, h)
//        Engine.get_singleton("Web").hide()

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.os.Bundle;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Locale;

public class Web extends GodotPlugin {
	private static final int REQ_LOCATION = 4731;

	private WebView view;
	private View customView;
	private String mode = "";  // "" | "yt" | "map"

	private LocationManager locationManager;
	private LocationListener locationListener;
	private volatile boolean hasFix = false;
	private volatile double lat = 21.5433;
	private volatile double lon = 39.1728;
	private volatile double heading = 0.0;
	private volatile double speed = 0.0;
	private volatile double accuracy = 30.0;

	public Web(Godot godot) {
		super(godot);
	}

	@Override
	public String getPluginName() {
		return "Web";
	}

	// --- WebView plumbing --------------------------------------------------

	private WebView ensureView(final Activity a) {
		if (view == null) {
			view = new WebView(a);
			WebSettings s = view.getSettings();
			s.setJavaScriptEnabled(true);
			s.setDomStorageEnabled(true);
			s.setDatabaseEnabled(true);
			s.setMediaPlaybackRequiresUserGesture(false);
			s.setLoadWithOverviewMode(true);
			s.setUseWideViewPort(true);
			s.setMixedContentMode(WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE);
			s.setUserAgentString("Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36");
			view.setBackgroundColor(Color.BLACK);
			view.setFocusable(true);
			view.setFocusableInTouchMode(true);
			view.setWebViewClient(new WebViewClient() {
				@Override
				public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
					String scheme = r.getUrl().getScheme();
					if (scheme == null) {
						return true;
					}
					// Keep browsing inside the in-car screen; block app deep links.
					return !(scheme.equals("http") || scheme.equals("https"));
				}
			});
			view.setWebChromeClient(new WebChromeClient() {
				@Override
				public void onShowCustomView(View v, CustomViewCallback cb) {
					if (customView != null) {
						cb.onCustomViewHidden();
						return;
					}
					customView = v;
					ViewGroup root = (ViewGroup) a.getWindow().getDecorView();
					root.addView(v, new FrameLayout.LayoutParams(
							ViewGroup.LayoutParams.MATCH_PARENT,
							ViewGroup.LayoutParams.MATCH_PARENT));
				}

				@Override
				public void onHideCustomView() {
					if (customView == null) {
						return;
					}
					ViewGroup root = (ViewGroup) a.getWindow().getDecorView();
					root.removeView(customView);
					customView = null;
				}
			});
			attach(a);
		}
		if (view.getParent() == null) {
			attach(a);
		}
		return view;
	}

	private void attach(Activity a) {
		ViewGroup root = (ViewGroup) a.getWindow().getDecorView();
		root.addView(view, new ViewGroup.LayoutParams(10, 10));
	}

	private void place(WebView v, int x, int y, int w, int h) {
		v.setX(x);
		v.setY(y);
		ViewGroup.LayoutParams lp = v.getLayoutParams();
		if (lp == null) {
			lp = new ViewGroup.LayoutParams(w, h);
		} else {
			lp.width = w;
			lp.height = h;
		}
		v.setLayoutParams(lp);
	}

	// --- YouTube -----------------------------------------------------------

	@UsedByGodot
	public void showYouTube(final int x, final int y, final int w, final int h) {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(() -> {
			WebView v = ensureView(a);
			place(v, x, y, w, h);
			v.setVisibility(View.VISIBLE);
			String cur = v.getUrl();
			if (!"yt".equals(mode) || cur == null || !cur.startsWith("https://m.youtube.com")) {
				v.loadUrl("https://m.youtube.com/");
			}
			mode = "yt";
			v.requestFocus();
		});
	}

	// --- GPS map -----------------------------------------------------------

	@UsedByGodot
	public void showMap(final int x, final int y, final int w, final int h) {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(() -> {
			WebView v = ensureView(a);
			place(v, x, y, w, h);
			v.setVisibility(View.VISIBLE);
			if (!"map".equals(mode)) {
				v.loadDataWithBaseURL("https://mc.local/", MAP_HTML, "text/html", "utf-8", null);
			}
			mode = "map";
			if (hasLocationPermission()) {
				startLocationUpdates(a);
			}
		});
	}

	@UsedByGodot
	public void mapLoc(final double la, final double lo, final double hd, final double sp) {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(() -> {
			if (view == null || !"map".equals(mode)) {
				return;
			}
			String js = String.format(Locale.US,
					"window.mcLoc&&window.mcLoc(%.6f,%.6f,%.1f,%.1f);", la, lo, hd, sp);
			view.evaluateJavascript(js, null);
		});
	}

	@UsedByGodot
	public void mapCenter() {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(() -> {
			if (view != null && "map".equals(mode)) {
				view.evaluateJavascript("window.mcCenter&&window.mcCenter();", null);
			}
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
				view.evaluateJavascript(
						"(function(){var v=document.querySelectorAll('video');"
								+ "for(var i=0;i<v.length;i++){try{v[i].pause();}catch(e){}}})();", null);
				view.setVisibility(View.GONE);
				view.clearFocus();
			}
			mode = "";
		});
	}

	@UsedByGodot
	public void close() {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(() -> {
			if (customView != null) {
				ViewGroup root = (ViewGroup) a.getWindow().getDecorView();
				root.removeView(customView);
				customView = null;
			}
			if (view != null) {
				ViewGroup parent = (ViewGroup) view.getParent();
				if (parent != null) {
					parent.removeView(view);
				}
				view.destroy();
				view = null;
			}
			mode = "";
		});
	}

	// --- device location ---------------------------------------------------

	@UsedByGodot
	public boolean hasLocationPermission() {
		Activity a = getActivity();
		if (a == null) {
			return false;
		}
		return a.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
				|| a.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED;
	}

	@UsedByGodot
	public void requestLocationPermission() {
		final Activity a = getActivity();
		if (a == null) {
			return;
		}
		a.runOnUiThread(() -> a.requestPermissions(new String[]{
				Manifest.permission.ACCESS_FINE_LOCATION,
				Manifest.permission.ACCESS_COARSE_LOCATION}, REQ_LOCATION));
	}

	@UsedByGodot
	public String getLocation() {
		final Activity a = getActivity();
		if (a == null || !hasLocationPermission()) {
			return "";
		}
		if (!hasFix) {
			Location l = lastKnown(a, LocationManager.GPS_PROVIDER);
			if (l == null) {
				l = lastKnown(a, LocationManager.NETWORK_PROVIDER);
			}
			if (l == null) {
				l = lastKnown(a, LocationManager.PASSIVE_PROVIDER);
			}
			if (l != null) {
				applyLocation(l);
			}
		}
		if (!hasFix) {
			return "";
		}
		return String.format(Locale.US, "%.6f,%.6f,%.1f,%.1f,%.1f", lat, lon, heading, speed, accuracy);
	}

	private Location lastKnown(Activity a, String provider) {
		try {
			if (locationManager == null) {
				locationManager = (LocationManager) a.getSystemService(Context.LOCATION_SERVICE);
			}
			if (locationManager == null) {
				return null;
			}
			return locationManager.getLastKnownLocation(provider);
		} catch (Exception ignored) {
			return null;
		}
	}

	private void startLocationUpdates(Activity a) {
		if (locationManager != null && locationListener != null) {
			return;
		}
		locationManager = (LocationManager) a.getSystemService(Context.LOCATION_SERVICE);
		if (locationManager == null) {
			return;
		}
		locationListener = new LocationListener() {
			@Override
			public void onLocationChanged(Location location) {
				applyLocation(location);
			}

			@Override
			public void onStatusChanged(String provider, int status, Bundle extras) {
			}

			@Override
			public void onProviderEnabled(String provider) {
			}

			@Override
			public void onProviderDisabled(String provider) {
			}
		};
		try {
			locationManager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, locationListener);
		} catch (Exception ignored) {
		}
		try {
			locationManager.requestLocationUpdates(LocationManager.NETWORK_PROVIDER, 1000L, 0f, locationListener);
		} catch (Exception ignored) {
		}
	}

	private void applyLocation(Location l) {
		if (l == null) {
			return;
		}
		lat = l.getLatitude();
		lon = l.getLongitude();
		if (l.hasBearing()) {
			heading = l.getBearing();
		}
		if (l.hasSpeed()) {
			speed = l.getSpeed();
		}
		if (l.hasAccuracy()) {
			accuracy = l.getAccuracy();
		}
		hasFix = true;
	}

	// --- Leaflet map page (OSM tiles) --------------------------------------

	private static final String MAP_HTML =
			"<!doctype html><html><head><meta charset='utf-8'>"
			+ "<meta name='viewport' content='width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no'>"
			+ "<link rel='stylesheet' href='https://unpkg.com/leaflet@1.9.4/dist/leaflet.css'>"
			+ "<style>html,body{margin:0;height:100%;background:#0b0f14;overflow:hidden}"
			+ ".mc-arrow{background:none;border:0}"
			+ "#hud{position:fixed;left:10px;bottom:10px;z-index:9999;background:rgba(8,12,18,.84);color:#e8f0ff;"
			+ "font:600 15px/1.3 system-ui,sans-serif;padding:8px 12px;border-radius:10px;border:1px solid rgba(80,140,255,.35)}"
			+ "#vol{position:fixed;right:10px;bottom:10px;z-index:9999;background:rgba(8,12,18,.84);color:#8fb8ff;"
			+ "font:600 14px system-ui,sans-serif;padding:8px 12px;border-radius:10px}"
			+ "</style></head><body><div id='m' style='position:absolute;inset:0'></div>"
			+ "<div id='hud'>Locating...</div><div id='vol'>0 km/h</div>"
			+ "<script src='https://unpkg.com/leaflet@1.9.4/dist/leaflet.js'></script>"
			+ "<script>"
			+ "var map=L.map('m',{zoomControl:false,attributionControl:false}).setView([21.5433,39.1728],15);"
			+ "L.control.zoom({position:'topleft'}).addTo(map);"
			+ "L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:19}).addTo(map);"
			+ "var icon=L.divIcon({className:'mc-arrow',html:'<div id=\\'arw\\' style=\\'width:34px;height:34px;transition:transform .15s linear\\'>"
			+ "<svg viewBox=\\'0 0 34 34\\' width=\\'34\\' height=\\'34\\'><circle cx=\\'17\\' cy=\\'17\\' r=\\'15\\' fill=\\'rgba(47,123,255,.22)\\' stroke=\\'#2f7bff\\' stroke-width=\\'2\\'/>"
			+ "<path d=\\'M17 5 L25 25 L17 20 L9 25 Z\\' fill=\\'#2f7bff\\'/></svg></div>',iconSize:[34,34],iconAnchor:[17,17]});"
			+ "var mk=L.marker([21.5433,39.1728],{icon:icon}).addTo(map);"
			+ "var ring=L.circle([21.5433,39.1728],{radius:30,color:'#2f7bff',weight:1,fillOpacity:.12}).addTo(map);"
			+ "var first=false;"
			+ "window.mcLoc=function(la,lo,hd,sp){"
			+ "var ll=[la,lo];mk.setLatLng(ll);ring.setLatLng(ll);"
			+ "var a=document.getElementById('arw');if(a)a.style.transform='rotate('+hd+'deg)';"
			+ "if(!first){first=true;map.setView(ll,17);}"
			+ "document.getElementById('hud').textContent='GPS  '+la.toFixed(5)+', '+lo.toFixed(5);"
			+ "document.getElementById('vol').textContent=Math.round(sp*3.6)+' km/h';"
			+ "};"
			+ "window.mcCenter=function(){map.setView(mk.getLatLng(),17);};"
			+ "</script></body></html>";
}
