Name:       remlay
Version:    1.5.1
Release:    0
Summary:    RPM package
License:    GPL-3.0
URL:        https://rustdesk.com
Vendor:     rustdesk <info@rustdesk.com>
Requires:   gtk3 libxcb1 libXfixes3 alsa-utils libXtst6 libva2 gstreamer-plugins-base gstreamer-plugin-pipewire
Recommends: libayatana-appindicator3-1 xdotool
Provides:   libdesktop_drop_plugin.so()(64bit), libdesktop_multi_window_plugin.so()(64bit), libfile_selector_linux_plugin.so()(64bit), libflutter_custom_cursor_plugin.so()(64bit), libflutter_linux_gtk.so()(64bit), libscreen_retriever_plugin.so()(64bit), libtray_manager_plugin.so()(64bit), liburl_launcher_linux_plugin.so()(64bit), libwindow_manager_plugin.so()(64bit), libwindow_size_plugin.so()(64bit), libtexture_rgba_renderer_plugin.so()(64bit)

# https://docs.fedoraproject.org/en-US/packaging-guidelines/Scriptlets/

%description
The best open-source remote desktop client software, written in Rust.

%prep
# we have no source, so nothing here

%build
# we have no source, so nothing here

# %global __python %{__python3}

%install

mkdir -p "%{buildroot}/usr/share/remlay" && cp -r ${HBB}/flutter/build/linux/x64/release/bundle/* -t "%{buildroot}/usr/share/remlay"
mkdir -p "%{buildroot}/usr/bin"
install -Dm 644 $HBB/res/remlay.service -t "%{buildroot}/usr/share/remlay/files"
install -Dm 644 $HBB/res/remlay.desktop -t "%{buildroot}/usr/share/remlay/files"
install -Dm 644 $HBB/res/remlay-link.desktop -t "%{buildroot}/usr/share/remlay/files"
install -Dm 644 $HBB/res/128x128@2x.png "%{buildroot}/usr/share/icons/hicolor/256x256/apps/remlay.png"
install -Dm 644 $HBB/res/scalable.svg "%{buildroot}/usr/share/icons/hicolor/scalable/apps/remlay.svg"

%files
/usr/share/remlay/*
/usr/share/remlay/files/remlay.service
/usr/share/icons/hicolor/256x256/apps/remlay.png
/usr/share/icons/hicolor/scalable/apps/remlay.svg
/usr/share/remlay/files/remlay.desktop
/usr/share/remlay/files/remlay-link.desktop

%changelog
# let's skip this for now

%pre
# can do something for centos7
case "$1" in
  1)
    # for install
  ;;
  2)
    # for upgrade
    systemctl stop remlay || true
  ;;
esac

%post
cp /usr/share/remlay/files/remlay.service /etc/systemd/system/remlay.service
cp /usr/share/remlay/files/remlay.desktop /usr/share/applications/
cp /usr/share/remlay/files/remlay-link.desktop /usr/share/applications/
ln -sf /usr/share/remlay/remlay /usr/bin/remlay
systemctl daemon-reload
systemctl enable remlay
systemctl start remlay
update-desktop-database

%preun
case "$1" in
  0)
    # for uninstall
    systemctl stop remlay || true
    systemctl disable remlay || true
    rm /etc/systemd/system/remlay.service || true
  ;;
  1)
    # for upgrade
  ;;
esac

%postun
case "$1" in
  0)
    # for uninstall
    rm /usr/bin/remlay || true
    rmdir /usr/lib/remlay || true
    rmdir /usr/local/remlay || true
    rmdir /usr/share/remlay || true
    rm /usr/share/applications/remlay.desktop || true
    rm /usr/share/applications/remlay-link.desktop || true
    update-desktop-database
  ;;
  1)
    # for upgrade
    rmdir /usr/lib/remlay || true
    rmdir /usr/local/remlay || true
  ;;
esac
