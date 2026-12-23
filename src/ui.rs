use std::{
    collections::HashMap,
    iter::FromIterator,
    sync::{Arc, Mutex},
};

use sciter::Value;

use hbb_common::{
    allow_err,
    config::{LocalConfig, PeerConfig},
    log,
};

#[cfg(not(feature = "flutter"))]
use crate::ui_session_interface::Session;
use crate::{common::get_app_name, ipc, ui_interface::*};

mod cm;
#[cfg(feature = "inline")]
pub mod inline;
pub mod remote;

#[allow(dead_code)]
type Status = (i32, bool, i64, String);

lazy_static::lazy_static! {
    // stupid workaround for https://sciter.com/forums/topic/crash-on-latest-tis-mac-sdk-sometimes/
    static ref STUPID_VALUES: Mutex<Vec<Arc<Vec<Value>>>> = Default::default();
}

#[cfg(not(feature = "flutter"))]
lazy_static::lazy_static! {
    pub static ref CUR_SESSION: Arc<Mutex<Option<Session<remote::SciterHandler>>>> = Default::default();
}

struct UIHostHandler;

pub fn start(args: &mut [String]) {
    #[cfg(target_os = "macos")]
    crate::platform::delegate::show_dock();
    #[cfg(all(target_os = "linux", feature = "inline"))]
    {
        let app_dir = std::env::var("APPDIR").unwrap_or("".to_string());
        let mut so_path = "/usr/share/remlay/libsciter-gtk.so".to_owned();
        for (prefix, dir) in [
            ("", "/usr"),
            ("", "/app"),
            (&app_dir, "/usr"),
            (&app_dir, "/app"),
        ]
        .iter()
        {
            let path = format!("{prefix}{dir}/share/remlay/libsciter-gtk.so");
            if std::path::Path::new(&path).exists() {
                so_path = path;
                break;
            }
        }
        sciter::set_library(&so_path).ok();
    }
    #[cfg(windows)]
    // Check if there is a sciter.dll nearby.
    if let Ok(exe) = std::env::current_exe() {
        if let Some(parent) = exe.parent() {
            let sciter_dll_path = parent.join("sciter.dll");
            if sciter_dll_path.exists() {
                // Try to set the sciter dll.
                let p = sciter_dll_path.to_string_lossy().to_string();
                log::debug!("Found dll:{}, \n {:?}", p, sciter::set_library(&p));
            }
        }
    }
    // https://github.com/c-smile/sciter-sdk/blob/master/include/sciter-x-types.h
    // https://github.com/rustdesk/rustdesk/issues/132#issuecomment-886069737
    #[cfg(windows)]
    allow_err!(sciter::set_options(sciter::RuntimeOptions::GfxLayer(
        sciter::GFX_LAYER::WARP
    )));
    use sciter::SCRIPT_RUNTIME_FEATURES::*;
    allow_err!(sciter::set_options(sciter::RuntimeOptions::ScriptFeatures(
        ALLOW_FILE_IO as u8 | ALLOW_SOCKET_IO as u8 | ALLOW_EVAL as u8 | ALLOW_SYSINFO as u8
    )));
    let mut frame = sciter::WindowBuilder::main_window().create();
    #[cfg(windows)]
    allow_err!(sciter::set_options(sciter::RuntimeOptions::UxTheming(true)));
    frame.set_title(&crate::get_app_name());
    #[cfg(target_os = "macos")]
    crate::platform::delegate::make_menubar(frame.get_host(), args.is_empty());
    #[cfg(windows)]
    crate::platform::try_set_window_foreground(frame.get_hwnd() as _);
    let page;
    if args.len() > 1 && args[0] == "--play" {
        args[0] = "--connect".to_owned();
        let path: std::path::PathBuf = (&args[1]).into();
        let id = path
            .file_stem()
            .map(|p| p.to_str().unwrap_or(""))
            .unwrap_or("")
            .to_owned();
        args[1] = id;
    }
    if args.is_empty() {
        std::thread::spawn(move || check_zombie());
        crate::common::check_software_update();
        frame.event_handler(UI {});
        frame.sciter_handler(UIHostHandler {});
        page = "index.html";
        // Start pulse audio local server.
        #[cfg(target_os = "linux")]
        std::thread::spawn(crate::ipc::start_pa);
    } else if args[0] == "--install" {
        frame.event_handler(UI {});
        frame.sciter_handler(UIHostHandler {});
        page = "install.html";
    } else if args[0] == "--cm" {
        frame.register_behavior("connection-manager", move || {
            Box::new(cm::SciterConnectionManager::new())
        });
        page = "cm.html";
        *cm::HIDE_CM.lock().unwrap() = crate::ipc::get_config("hide_cm")
            .ok()
            .flatten()
            .unwrap_or_default()
            == "true";
    } else if (args[0] == "--connect"
        || args[0] == "--file-transfer"
        || args[0] == "--port-forward"
        || args[0] == "--rdp")
        && args.len() > 1
    {
        #[cfg(windows)]
        {
            let hw = frame.get_host().get_hwnd();
            crate::platform::windows::enable_lowlevel_keyboard(hw as _);
        }
        let mut iter = args.iter();
        let Some(cmd) = iter.next() else {
            log::error!("Failed to get cmd arg");
            return;
        };
        let cmd = cmd.to_owned();
        let Some(id) = iter.next() else {
            log::error!("Failed to get id arg");
            return;
        };
        let id = id.to_owned();
        let pass = iter.next().unwrap_or(&"".to_owned()).clone();
        let args: Vec<String> = iter.map(|x| x.clone()).collect();
        frame.set_title(&id);
        frame.register_behavior("native-remote", move || {
            let handler =
                remote::SciterSession::new(cmd.clone(), id.clone(), pass.clone(), args.clone());
            #[cfg(not(feature = "flutter"))]
            {
                *CUR_SESSION.lock().unwrap() = Some(handler.inner());
            }
            Box::new(handler)
        });
        page = "remote.html";
    } else {
        log::error!("Wrong command: {:?}", args);
        return;
    }
    #[cfg(feature = "inline")]
    {
        let html = if page == "index.html" {
            inline::get_index()
        } else if page == "cm.html" {
            inline::get_cm()
        } else if page == "install.html" {
            inline::get_install()
        } else {
            inline::get_remote()
        };
        frame.load_html(html.as_bytes(), Some(page));
    }
    #[cfg(not(feature = "inline"))]
    frame.load_file(&format!(
        "file://{}/src/ui/{}",
        std::env::current_dir()
            .map(|c| c.display().to_string())
            .unwrap_or("".to_owned()),
        page
    ));
    let hide_cm = *cm::HIDE_CM.lock().unwrap();
    if !args.is_empty() && args[0] == "--cm" && hide_cm {
        // run_app calls expand(show) + run_loop, we use collapse(hide) + run_loop instead to create a hidden window
        frame.collapse(true);
        frame.run_loop();
        return;
    }
    frame.run_app();
}

struct UI {}

impl UI {
    fn recent_sessions_updated(&self) -> bool {
        recent_sessions_updated()
    }

    fn get_id(&self) -> String {
        ipc::get_id()
    }

    fn temporary_password(&mut self) -> String {
        temporary_password()
    }

    fn update_temporary_password(&self) {
        update_temporary_password()
    }

    fn set_permanent_password(&self, password: String) {
        let _ = set_permanent_password_with_result(password);
    }

    fn is_local_permanent_password_set(&self) -> bool {
        is_local_permanent_password_set()
    }

    fn is_permanent_password_set(&self) -> bool {
        is_permanent_password_set()
    }

    fn get_remote_id(&mut self) -> String {
        LocalConfig::get_remote_id()
    }

    fn set_remote_id(&mut self, id: String) {
        LocalConfig::set_remote_id(&id);
    }

    fn goto_install(&mut self) {
        goto_install();
    }

    fn install_me(&mut self, _options: String, _path: String) {
        install_me(_options, _path, false, false);
    }

    fn update_me(&self, _path: String) {
        update_me(_path);
    }

    fn run_without_install(&self) {
        run_without_install();
    }

    fn show_run_without_install(&self) -> bool {
        show_run_without_install()
    }

    fn get_license(&self) -> String {
        get_license()
    }

    fn get_option(&self, key: String) -> String {
        get_option(key)
    }

    fn get_local_option(&self, key: String) -> String {
        get_local_option(key)
    }

    fn set_local_option(&self, key: String, value: String) {
        set_local_option(key, value);
    }

    fn peer_has_password(&self, id: String) -> bool {
        peer_has_password(id)
    }

    fn forget_password(&self, id: String) {
        forget_password(id)
    }

    fn get_peer_option(&self, id: String, name: String) -> String {
        get_peer_option(id, name)
    }

    fn set_peer_option(&self, id: String, name: String, value: String) {
        set_peer_option(id, name, value)
    }

    fn using_public_server(&self) -> bool {
        crate::using_public_server()
    }

    fn is_incoming_only(&self) -> bool {
        hbb_common::config::is_incoming_only()
    }

    pub fn is_outgoing_only(&self) -> bool {
        hbb_common::config::is_outgoing_only()
    }

    pub fn is_custom_client(&self) -> bool {
        crate::common::is_custom_client()
    }

    pub fn is_disable_settings(&self) -> bool {
        hbb_common::config::is_disable_settings()
    }

    pub fn is_disable_account(&self) -> bool {
        hbb_common::config::is_disable_account()
    }

    pub fn is_disable_installation(&self) -> bool {
        hbb_common::config::is_disable_installation()
    }

    pub fn is_disable_ab(&self) -> bool {
        hbb_common::config::is_disable_ab()
    }

    fn get_options(&self) -> Value {
        let hashmap: HashMap<String, String> =
            serde_json::from_str(&get_options()).unwrap_or_default();
        let mut m = Value::map();
        for (k, v) in hashmap {
            m.set_item(k, v);
        }
        m
    }

    fn test_if_valid_server(&self, host: String, test_with_proxy: bool) -> String {
        test_if_valid_server(host, test_with_proxy)
    }

    fn get_sound_inputs(&self) -> Value {
        Value::from_iter(get_sound_inputs())
    }

    fn set_options(&self, v: Value) {
        let mut m = HashMap::new();
        for (k, v) in v.items() {
            if let Some(k) = k.as_string() {
                if let Some(v) = v.as_string() {
                    if !v.is_empty() {
                        m.insert(k, v);
                    }
                }
            }
        }
        set_options(m);
    }

    fn set_option(&self, key: String, value: String) {
        set_option(key, value);
    }

    fn install_path(&mut self) -> String {
        install_path()
    }

    fn install_options(&self) -> String {
        install_options()
    }

    fn get_socks(&self) -> Value {
        Value::from_iter(get_socks())
    }

    fn set_socks(&self, proxy: String, username: String, password: String) {
        set_socks(proxy, username, password)
    }

    fn is_installed(&self) -> bool {
        is_installed()
    }

    fn get_supported_privacy_mode_impls(&self) -> String {
        serde_json::to_string(&crate::privacy_mode::get_supported_privacy_mode_impl())
            .unwrap_or_default()
    }

    fn is_root(&self) -> bool {
        is_root()
    }

    fn is_release(&self) -> bool {
        #[cfg(not(debug_assertions))]
        return true;
        #[cfg(debug_assertions)]
        return false;
    }

    fn is_share_rdp(&self) -> bool {
        is_share_rdp()
    }

    fn set_share_rdp(&self, _enable: bool) {
        set_share_rdp(_enable);
    }

    fn is_installed_lower_version(&self) -> bool {
        is_installed_lower_version()
    }

    fn closing(&mut self, x: i32, y: i32, w: i32, h: i32) {
        crate::server::input_service::fix_key_down_timeout_at_exit();
        LocalConfig::set_size(x, y, w, h);
    }

    fn get_size(&mut self) -> Value {
        let s = LocalConfig::get_size();
        let mut v = Vec::new();
        v.push(s.0);
        v.push(s.1);
        v.push(s.2);
        v.push(s.3);
        Value::from_iter(v)
    }

    fn get_mouse_time(&self) -> f64 {
        get_mouse_time()
    }

    fn check_mouse_time(&self) {
        check_mouse_time()
    }

    fn get_connect_status(&mut self) -> Value {
        let mut v = Value::array(0);
        let x = get_connect_status();
        v.push(x.status_num);
        v.push(x.key_confirmed);
        v.push(x.id);
        v
    }

    #[inline]
    fn get_peer_value(id: String, p: PeerConfig) -> Value {
        let values = vec![
            id,
            p.info.username.clone(),
            p.info.hostname.clone(),
            p.info.platform.clone(),
            p.options.get("alias").unwrap_or(&"".to_owned()).to_owned(),
        ];
        Value::from_iter(values)
    }

    fn get_peer(&self, id: String) -> Value {
        let c = get_peer(id.clone());
        Self::get_peer_value(id, c)
    }

    fn get_fav(&self) -> Value {
        Value::from_iter(get_fav())
    }

    fn store_fav(&self, fav: Value) {
        let mut tmp = vec![];
        fav.values().for_each(|v| {
            if let Some(v) = v.as_string() {
                if !v.is_empty() {
                    tmp.push(v);
                }
            }
        });
        store_fav(tmp);
    }

    fn get_recent_sessions(&mut self) -> Value {
        // to-do: limit number of recent sessions, and remove old peer file
        let peers: Vec<Value> = PeerConfig::peers(None)
            .drain(..)
            .map(|p| Self::get_peer_value(p.0, p.2))
            .collect();
        Value::from_iter(peers)
    }

    fn get_icon(&mut self) -> String {
        get_icon()
    }

    fn remove_peer(&mut self, id: String) {
        PeerConfig::remove(&id);
    }

    fn remove_discovered(&mut self, id: String) {
        remove_discovered(id);
    }

    fn send_wol(&mut self, id: String) {
        crate::lan::send_wol(id)
    }

    fn new_remote(&mut self, id: String, remote_type: String, force_relay: bool) {
        new_remote(id, remote_type, force_relay)
    }

    fn is_process_trusted(&mut self, _prompt: bool) -> bool {
        is_process_trusted(_prompt)
    }

    fn is_can_screen_recording(&mut self, _prompt: bool) -> bool {
        is_can_screen_recording(_prompt)
    }

    fn is_installed_daemon(&mut self, _prompt: bool) -> bool {
        is_installed_daemon(_prompt)
    }

    fn get_error(&mut self) -> String {
        get_error()
    }

    fn is_login_wayland(&mut self) -> bool {
        is_login_wayland()
    }

    fn current_is_wayland(&mut self) -> bool {
        current_is_wayland()
    }

    fn get_software_update_url(&self) -> String {
        crate::SOFTWARE_UPDATE_URL.lock().unwrap().clone()
    }

    fn get_new_version(&self) -> String {
        get_new_version()
    }

    fn get_version(&self) -> String {
        get_version()
    }

    fn get_fingerprint(&self) -> String {
        get_fingerprint()
    }

    fn get_app_name(&self) -> String {
        get_app_name()
    }

    fn get_software_ext(&self) -> String {
        #[cfg(windows)]
        let p = "exe";
        #[cfg(target_os = "macos")]
        let p = "dmg";
        #[cfg(target_os = "linux")]
        let p = "deb";
        p.to_owned()
    }

    fn get_software_store_path(&self) -> String {
        let mut p = std::env::temp_dir();
        let name = crate::SOFTWARE_UPDATE_URL
            .lock()
            .unwrap()
            .split("/")
            .last()
            .map(|x| x.to_owned())
            .unwrap_or(crate::get_app_name());
        p.push(name);
        format!("{}.{}", p.to_string_lossy(), self.get_software_ext())
    }

    fn create_shortcut(&self, _id: String) {
        #[cfg(windows)]
        create_shortcut(_id)
    }

    fn discover(&self) {
        std::thread::spawn(move || {
            allow_err!(crate::lan::discover());
        });
    }

    fn get_lan_peers(&self) -> String {
        // let peers = get_lan_peers()
        //     .into_iter()
        //     .map(|mut peer| {
        //         (
        //             peer.remove("id").unwrap_or_default(),
        //             peer.remove("username").unwrap_or_default(),
        //             peer.remove("hostname").unwrap_or_default(),
        //             peer.remove("platform").unwrap_or_default(),
        //         )
        //     })
        //     .collect::<Vec<(String, String, String, String)>>();
        serde_json::to_string(&get_lan_peers()).unwrap_or_default()
    }

    fn get_uuid(&self) -> String {
        get_uuid()
    }

    fn open_url(&self, url: String) {
        #[cfg(windows)]
        let p = "explorer";
        #[cfg(target_os = "macos")]
        let p = "open";
        #[cfg(target_os = "linux")]
        let p = if std::path::Path::new("/usr/bin/firefox").exists() {
            "firefox"
        } else {
            "xdg-open"
        };
        allow_err!(std::process::Command::new(p).arg(url).spawn());
    }

    fn change_id(&self, id: String) {
        reset_async_job_status();
        let old_id = self.get_id();
        change_id_shared(id, old_id);
    }

    fn http_request(&self, url: String, method: String, body: Option<String>, header: String) {
        http_request(url, method, body, header)
    }

    fn post_request(&self, url: String, body: String, header: String) {
        post_request(url, body, header)
    }

    fn is_ok_change_id(&self) -> bool {
        hbb_common::machine_uid::get().is_ok()
    }

    fn get_async_job_status(&self) -> String {
        get_async_job_status()
    }

    fn get_http_status(&self, url: String) -> Option<String> {
        get_async_http_status(url)
    }

    fn t(&self, name: String) -> String {
        crate::client::translate(name)
    }

    fn is_xfce(&self) -> bool {
        crate::platform::is_xfce()
    }

    fn get_api_server(&self) -> String {
        get_api_server()
    }

    fn has_hwcodec(&self) -> bool {
        has_hwcodec()
    }

    fn has_vram(&self) -> bool {
        has_vram()
    }

    fn get_langs(&self) -> String {
        get_langs()
    }

    fn video_save_directory(&self, root: bool) -> String {
        video_save_directory(root)
    }

    fn handle_relay_id(&self, id: String) -> String {
        handle_relay_id(&id).to_owned()
    }

    fn get_login_device_info(&self) -> String {
        get_login_device_info_json()
    }

    fn support_remove_wallpaper(&self) -> bool {
        support_remove_wallpaper()
    }

    fn has_valid_2fa(&self) -> bool {
        has_valid_2fa()
    }

    fn generate2fa(&self) -> String {
        generate2fa()
    }

    pub fn verify2fa(&self, code: String) -> bool {
        verify2fa(code)
    }

    fn verify_login(&self, raw: String, id: String) -> bool {
        crate::verify_login(&raw, &id)
    }

    fn generate_2fa_img_src(&self, data: String) -> String {
        let v = qrcode_generator::to_png_to_vec(data, qrcode_generator::QrCodeEcc::Low, 128)
            .unwrap_or_default();
        let s = hbb_common::sodiumoxide::base64::encode(
            v,
            hbb_common::sodiumoxide::base64::Variant::Original,
        );
        format!("data:image/png;base64,{s}")
    }

    pub fn check_hwcodec(&self) {
        check_hwcodec()
    }

    fn is_option_fixed(&self, key: String) -> bool {
        crate::ui_interface::is_option_fixed(&key)
    }

    fn get_builtin_option(&self, key: String) -> String {
        crate::ui_interface::get_builtin_option(&key)
    }

    fn is_remote_modify_enabled_by_control_permissions(&self) -> String {
        match crate::ui_interface::is_remote_modify_enabled_by_control_permissions() {
            Some(true) => "true",
            Some(false) => "false",
            None => "",
        }
        .to_string()
    }
}

impl sciter::EventHandler for UI {
    sciter::dispatch_script_call! {
        fn t(String);
        fn get_api_server();
        fn is_xfce();
        fn using_public_server();
        fn is_custom_client();
        fn is_outgoing_only();
        fn is_incoming_only();
        fn is_disable_settings();
        fn is_disable_account();
        fn is_disable_installation();
        fn is_disable_ab();
        fn get_id();
        fn temporary_password();
        fn update_temporary_password();
        fn set_permanent_password(String);
        fn is_local_permanent_password_set();
        fn is_permanent_password_set();
        fn get_remote_id();
        fn set_remote_id(String);
        fn closing(i32, i32, i32, i32);
        fn get_size();
        fn new_remote(String, String, bool);
        fn send_wol(String);
        fn remove_peer(String);
        fn remove_discovered(String);
        fn get_connect_status();
        fn get_mouse_time();
        fn check_mouse_time();
        fn get_recent_sessions();
        fn get_peer(String);
        fn get_fav();
        fn store_fav(Value);
        fn recent_sessions_updated();
        fn get_icon();
        fn install_me(String, String);
        fn is_installed();
        fn get_supported_privacy_mode_impls();
        fn is_root();
        fn is_release();
        fn set_socks(String, String, String);
        fn get_socks();
        fn is_share_rdp();
        fn set_share_rdp(bool);
        fn is_installed_lower_version();
        fn install_path();
        fn install_options();
        fn goto_install();
        fn is_process_trusted(bool);
        fn is_can_screen_recording(bool);
        fn is_installed_daemon(bool);
        fn get_error();
        fn is_login_wayland();
        fn current_is_wayland();
        fn get_options();
        fn get_option(String);
        fn get_local_option(String);
        fn set_local_option(String, String);
        fn get_peer_option(String, String);
        fn peer_has_password(String);
        fn forget_password(String);
        fn set_peer_option(String, String, String);
        fn get_license();
        fn test_if_valid_server(String, bool);
        fn get_sound_inputs();
        fn set_options(Value);
        fn set_option(String, String);
        fn get_software_update_url();
        fn get_new_version();
        fn get_version();
        fn get_fingerprint();
        fn update_me(String);
        fn show_run_without_install();
        fn run_without_install();
        fn get_app_name();
        fn get_software_store_path();
        fn get_software_ext();
        fn open_url(String);
        fn change_id(String);
        fn get_async_job_status();
        fn post_request(String, String, String);
        fn is_ok_change_id();
        fn create_shortcut(String);
        fn discover();
        fn get_lan_peers();
        fn get_uuid();
        fn has_hwcodec();
        fn has_vram();
        fn get_langs();
        fn video_save_directory(bool);
        fn handle_relay_id(String);
        fn get_login_device_info();
        fn support_remove_wallpaper();
        fn has_valid_2fa();
        fn generate2fa();
        fn generate_2fa_img_src(String);
        fn verify2fa(String);
        fn check_hwcodec();
        fn verify_login(String, String);
        fn is_option_fixed(String);
        fn get_builtin_option(String);
        fn is_remote_modify_enabled_by_control_permissions();
    }
}

impl sciter::host::HostHandler for UIHostHandler {
    fn on_graphics_critical_failure(&mut self) {
        log::error!("Critical rendering error: e.g. DirectX gfx driver error. Most probably bad gfx drivers.");
    }
}

#[cfg(not(target_os = "linux"))]
fn get_sound_inputs() -> Vec<String> {
    let mut out = Vec::new();
    use cpal::traits::{DeviceTrait, HostTrait};
    let host = cpal::default_host();
    if let Ok(devices) = host.devices() {
        for device in devices {
            if device.default_input_config().is_err() {
                continue;
            }
            if let Ok(name) = device.name() {
                out.push(name);
            }
        }
    }
    out
}

#[cfg(target_os = "linux")]
fn get_sound_inputs() -> Vec<String> {
    crate::platform::linux::get_pa_sources()
        .drain(..)
        .map(|x| x.1)
        .collect()
}

// sacrifice some memory
pub fn value_crash_workaround(values: &[Value]) -> Arc<Vec<Value>> {
    let persist = Arc::new(values.to_vec());
    STUPID_VALUES.lock().unwrap().push(persist.clone());
    persist
}

pub fn get_icon() -> String {
    // 128x128
    #[cfg(target_os = "macos")]
    // 128x128 on 160x160 canvas, then shrink to 128, mac looks better with padding
    {
        "data:image/png;base64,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".into()
    }
    #[cfg(not(target_os = "macos"))] // 128x128 no padding
    {
        "data:image/png;base64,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".into()
    }
}
