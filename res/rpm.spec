Name:       remlay
Version:    1.5.1
Release:    0
Summary:    RPM package
License:    GPL-3.0
URL:        https://rustdesk.com
Vendor:     rustdesk <info@rustdesk.com>
Requires:   gtk3 libxcb libXfixes alsa-lib libva2 gstreamer1-plugins-base
Recommends: libayatana-appindicator-gtk3 libxdo

# https://docs.fedoraproject.org/en-US/packaging-guidelines/Scriptlets/

%description
The best open-source remote desktop client software, written in Rust.

%prep
# we have no source, so nothing here

%build
# we have no source, so nothing here

%global __python %{__python3}

%install
mkdir -p %{buildroot}/usr/bin/
mkdir -p %{buildroot}/usr/share/remlay/
mkdir -p %{buildroot}/usr/share/remlay/files/
mkdir -p %{buildroot}/usr/share/icons/hicolor/256x256/apps/
mkdir -p %{buildroot}/usr/share/icons/hicolor/scalable/apps/
install -m 755 $HBB/target/release/remlay %{buildroot}/usr/bin/remlay
install $HBB/libsciter-gtk.so %{buildroot}/usr/share/remlay/libsciter-gtk.so
install $HBB/res/remlay.service %{buildroot}/usr/share/remlay/files/
install $HBB/res/128x128@2x.png %{buildroot}/usr/share/icons/hicolor/256x256/apps/remlay.png
install $HBB/res/scalable.svg %{buildroot}/usr/share/icons/hicolor/scalable/apps/remlay.svg
install $HBB/res/remlay.desktop %{buildroot}/usr/share/remlay/files/
install $HBB/res/remlay-link.desktop %{buildroot}/usr/share/remlay/files/

%files
/usr/bin/remlay
/usr/share/remlay/libsciter-gtk.so
/usr/share/remlay/files/remlay.service
/usr/share/icons/hicolor/256x256/apps/remlay.png
/usr/share/icons/hicolor/scalable/apps/remlay.svg
/usr/share/remlay/files/remlay.desktop
/usr/share/remlay/files/remlay-link.desktop
/usr/share/remlay/files/__pycache__/*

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
    rm /usr/share/applications/remlay.desktop || true
    rm /usr/share/applications/remlay-link.desktop || true
    update-desktop-database
  ;;
  1)
    # for upgrade
  ;;
esac
