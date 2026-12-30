# Local build from this checkout, including uncommitted changes.
pkgbase=harmony-shell
pkgname=(harmony-shell harmony-sddm)
pkgver=0
pkgrel=1
arch=(x86_64)
url='https://github.com/rwwiv/harmony-shell'
license=(MIT)
makedepends=(pam python qt6-base systemd-libs tinysparql)
options=(!debug)

build() {
    # makepkg's Arch compiler and linker flags are argument lists.
    # shellcheck disable=SC2086
    cc $CPPFLAGS $CFLAGS -std=c17 -Wall -Wextra -fstack-protector-strong \
        $LDFLAGS -Wl,-z,noexecstack -o "$srcdir/fingerprint-auth" \
        "$startdir/integrations/pam/harmony-fingerprint-auth.c" -lpam -lsystemd
    make --no-print-directory -C "$startdir" wallpaper-cache WALLPAPER_CACHE_OUT="$srcdir/wallpaper-cache"
    make --no-print-directory -C "$startdir" launcher-media LAUNCHER_MEDIA_OUT="$srcdir/harmony-launcher-media"
    make --no-print-directory -C "$startdir" launcher-command LAUNCHER_COMMAND_OUT="$srcdir/harmony-launcher-command"
    make --no-print-directory -C "$startdir" theme-helper THEME_HELPER_OUT="$srcdir/harmony-theme"
}

package_harmony-shell() {
    pkgdesc='Harmony desktop shell and session locker for Wayland'
    license=(MIT Apache-2.0 OFL-1.1 Unicode-3.0)
    depends=(bash coreutils glib2 glibc networkmanager pam python
             python-gobject python-pillow qt6-declarative quickshell systemd systemd-libs
             ttf-jetbrains-mono-nerd util-linux)
    optdepends=('brightnessctl: display and keyboard backlight controls'
                'cliphist: clipboard history'
                'ddcutil-service: external monitor brightness'
                'fprintd: fingerprint unlock'
                'gtk3: XDG desktop entry launching'
                'hyprland: compositor integration'
                'libnotify: launcher and screenshot notifications'
                'libxkbcommon: physical key code labels'
                'localsearch: launcher indexed file and content search'
                'numbat: launcher calculations'
                'openssh: SSH tunnels'
                'pipewire-pulse: audio control through pactl'
                'qt6-imageformats: additional wallpaper and clipboard image formats (including WebP and TIFF)'
                'satty>=0.23.1: screenshot annotation'
                'tailscale: VPN controls'
                'uwsm: application launch scopes and logout in UWSM sessions'
                'voxtype: optional Harmony dictation OSD theme'
                'wireplumber: audio control through wpctl'
                'wl-clipboard: clipboard and screenshot copying')
    backup=(etc/pam.d/harmony-lock etc/pam.d/harmony-lock-fingerprint)

    python -B "$startdir/deploy/stage_arch.py" shell "$pkgdir"
    install -Dm755 "$srcdir/fingerprint-auth" "$pkgdir/usr/lib/harmony/lock/fingerprint-auth"
    install -Dm755 "$srcdir/wallpaper-cache" "$pkgdir/usr/lib/harmony/harmony-panel/wallpaper-cache"
    install -Dm755 "$srcdir/harmony-launcher-media" "$pkgdir/usr/lib/harmony/dmenu/harmony-launcher-media"
    install -Dm755 "$srcdir/harmony-launcher-command" "$pkgdir/usr/lib/harmony/dmenu/harmony-launcher-command"
    install -Dm755 "$srcdir/harmony-theme" "$pkgdir/usr/lib/harmony/harmony-panel/harmony-theme"
}

package_harmony-sddm() {
    pkgdesc='Harmony Qt 6 login theme for SDDM'
    arch=(any)
    license=(MIT OFL-1.1)
    depends=(sddm qt6-declarative)

    python -B "$startdir/deploy/stage_arch.py" sddm "$pkgdir"
}
