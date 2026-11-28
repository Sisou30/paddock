//! Desktop shell for Paddock: a window around the same interface as the wall tablet.
//! The interface talks to Home Assistant by itself (WebSocket); this shell only adds
//! what a browser tab gives for free: links in the system browser, full screen, a remembered window,
//! and the sign-in requests, which Home Assistant only answers to its own pages.

use std::time::Duration;
use tauri::Manager;
use tauri_plugin_opener::OpenerExt;

/// Opens a link of the interface (game pages, sources…) in the system browser. Web addresses only.
#[tauri::command]
fn open_external(app: tauri::AppHandle, url: String) -> Result<(), String> {
    if !(url.starts_with("https://") || url.starts_with("http://")) {
        return Err("only web addresses can be opened".into());
    }
    app.opener().open_url(url, None::<&str>).map_err(|e| e.to_string())
}

/// F11, like a browser: the interface over the whole screen, e.g. on a spare monitor.
#[tauri::command]
fn toggle_fullscreen(window: tauri::WebviewWindow) -> Result<(), String> {
    let full = window.is_fullscreen().map_err(|e| e.to_string())?;
    window.set_fullscreen(!full).map_err(|e| e.to_string())
}

/// The only addresses the shell sends anything to: the sign-in of the Home Assistant the person typed.
fn sign_in_address(url: &str) -> Result<reqwest::Url, String> {
    let address = reqwest::Url::parse(url).map_err(|e| e.to_string())?;
    let path = address.path();
    let sign_in = path == "/auth/login_flow" || path.starts_with("/auth/login_flow/") || path == "/auth/token" || path == "/auth/revoke";
    if !matches!(address.scheme(), "http" | "https") || !sign_in {
        return Err("only the sign-in of Home Assistant can be reached".into());
    }
    Ok(address)
}

/// Signing in with a name and a password. The interface cannot send these requests itself: Home Assistant
/// only answers them to a page it serves, and this window is not one. No redirection is followed:
/// a password never travels anywhere else. Answers the status and the body as received; the interface reads them.
#[tauri::command]
async fn sign_in_post(url: String, body: String, form: bool) -> Result<(u16, String), String> {
    let address = sign_in_address(&url)?;
    let client = reqwest::Client::builder()
        .timeout(Duration::from_secs(15))
        .redirect(reqwest::redirect::Policy::none())
        .build()
        .map_err(|e| e.to_string())?;
    let kind = if form { "application/x-www-form-urlencoded" } else { "application/json" };
    let response = client.post(address).header("Content-Type", kind).body(body).send().await.map_err(|e| e.to_string())?;
    let status = response.status().as_u16();
    Ok((status, response.text().await.map_err(|e| e.to_string())?))
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_window_state::Builder::default().build())
        .invoke_handler(tauri::generate_handler![open_external, toggle_fullscreen, sign_in_post])
        .setup(|app| {
            // shown once the saved size and position are applied: no jump at start
            if let Some(window) = app.get_webview_window("main") {
                let _ = window.show();
            }
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("Paddock could not start");
}

#[cfg(test)]
mod tests {
    use super::sign_in_address;

    #[test]
    fn the_sign_in_of_home_assistant_is_reached() {
        for url in [
            "http://home.test:8123/auth/login_flow",
            "https://home.test/auth/login_flow/0123abcd",
            "http://192.168.1.10:8123/auth/token",
            "http://home.test:8123/auth/revoke",
        ] {
            assert!(sign_in_address(url).is_ok(), "{url}");
        }
    }

    #[test]
    fn nothing_else_is() {
        for url in [
            "http://home.test:8123/api/states",
            "http://home.test:8123/auth/login_flow/../../api/services/lock/unlock",
            "http://home.test:8123/auth/tokens",
            "file:///auth/token",
            "not an address",
        ] {
            assert!(sign_in_address(url).is_err(), "{url}");
        }
    }
}
