#!/bin/bash
# LARP OS - Stage 1 build script
# Builds a bootable live ISO: Linux kernel + Ubuntu 24.04 base + LARP branding.
# Run inside Ubuntu (WSL is fine):  sudo ./build.sh
set -euo pipefail

OS_NAME="LARP"
OS_ID="larp"
OS_VERSION="1.1"
USERNAME="larp"
SUITE="noble"                                  # Ubuntu 24.04 base
MIRROR="http://archive.ubuntu.com/ubuntu/"

HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="${WORK:-/var/tmp/larp-work}"             # build area: must be on the Linux disk, not C:
CHROOT="$WORK/chroot"
ISO_DIR="$WORK/iso"
OUT="$HERE/${OS_ID}-${OS_VERSION}.iso"

[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo ./build.sh"; exit 1; }

echo "==> [1/6] Installing build tools"
apt-get install -y debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin grub-common mtools >/dev/null

cleanup() {
    for m in dev/pts dev proc sys run; do
        mountpoint -q "$CHROOT/$m" && umount -l "$CHROOT/$m" || true
    done
}
trap cleanup EXIT

echo "==> [2/6] Creating base system (debootstrap, takes a while the first time)"
# LARP is an AI/ML OS now. If a cached chroot was built for another flavor
# (e.g. the old security build), rebuild it clean so the image stays pure.
FLAVOR=ai
if [ -f "$CHROOT/.base-done" ] && [ "$(cat "$CHROOT/.flavor" 2>/dev/null)" != "$FLAVOR" ]; then
    echo "    switching to the AI/ML flavor - rebuilding the base system clean (one time)"
    rm -rf "$CHROOT"
fi
if [ ! -f "$CHROOT/.base-done" ]; then
    rm -rf "$CHROOT"; mkdir -p "$CHROOT"
    debootstrap --arch=amd64 --variant=minbase "$SUITE" "$CHROOT" "$MIRROR"
    touch "$CHROOT/.base-done"; echo "$FLAVOR" > "$CHROOT/.flavor"
fi

echo "==> [3/6] Installing kernel and live-boot packages"
for m in dev dev/pts proc sys run; do mount --bind "/$m" "$CHROOT/$m"; done
cat > "$CHROOT/etc/apt/sources.list" <<EOF
deb $MIRROR $SUITE main restricted universe multiverse
deb $MIRROR $SUITE-updates main restricted universe multiverse
deb http://security.ubuntu.com/ubuntu/ $SUITE-security main restricted universe multiverse
EOF
rm -f "$CHROOT/etc/resolv.conf"
cp -L /etc/resolv.conf "$CHROOT/etc/resolv.conf"   # temporary DNS for the build
chroot "$CHROOT" /bin/bash -e <<'EOF'
export DEBIAN_FRONTEND=noninteractive
echo "larp" > /etc/hostname
# A flaky third-party mirror (e.g. Metasploit) must not abort the whole build:
# apt ignores the failed index and uses the cached one. Ubuntu's own repos still work.
apt-get update -qq || apt-get update -qq || true
apt-get install -y -qq --no-install-recommends \
    linux-image-generic casper systemd-sysv sudo \
    network-manager iproute2 iputils-ping ca-certificates curl \
    nano less bash-completion locales console-setup kbd unzip ca-certificates \
    plymouth plymouth-label >/dev/null
locale-gen en_US.UTF-8 >/dev/null

# Stage 3: graphics (X11), window manager, panel, terminal, VMware tools
apt-get install -y -qq --no-install-recommends \
    xserver-xorg-core xserver-xorg-legacy xserver-xorg-input-libinput \
    xserver-xorg-video-vmware xserver-xorg-video-fbdev xinit x11-xserver-utils \
    openbox feh alacritty xdg-utils librsvg2-common \
    picom rofi polybar dunst maim xclip i3lock \
    fonts-jetbrains-mono fonts-inter fonts-font-awesome papirus-icon-theme materia-gtk-theme \
    libxkbcommon-x11-0 libx11-xcb1 libxcursor1 libxi6 libxrandr2 \
    libgl1-mesa-dri libegl-mesa0 libglx-mesa0 mesa-utils libpam-systemd dbus-user-session \
    open-vm-tools open-vm-tools-desktop fonts-dejavu-core fonts-liberation tzdata systemd-timesyncd >/dev/null

# LARP rule: Indian time
ln -sf /usr/share/zoneinfo/Asia/Kolkata /etc/localtime
echo Asia/Kolkata > /etc/timezone
# VMware gives the VM local (not UTC) hardware time: tell Linux, then correct it from the internet
printf '0.0 0 0.0\n0\nLOCAL\n' > /etc/adjtime

# Chrome, straight from Google
if curl -fsSL -o /tmp/chrome.deb https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb; then
    apt-get install -y -qq /tmp/chrome.deb >/dev/null && echo "    Chrome installed"
    rm -f /tmp/chrome.deb
else
    echo "    WARNING: could not download Chrome (no internet?) - continuing without it"
fi

# JetBrainsMono Nerd Font (icons in the bar + launcher)
if [ -f /usr/share/fonts/nerd/JetBrainsMonoNerdFont-Regular.ttf ]; then
    echo "    Nerd Font already present, skipping"
elif curl -fsSL -o /tmp/nf.zip https://github.com/ryanoasis/nerd-fonts/releases/download/v3.2.0/JetBrainsMono.zip; then
    mkdir -p /usr/share/fonts/nerd
    unzip -o -q /tmp/nf.zip 'JetBrainsMonoNerdFont-Regular.ttf' 'JetBrainsMonoNerdFont-Bold.ttf' -d /usr/share/fonts/nerd && echo "    Nerd Font installed"
    rm -f /tmp/nf.zip; fc-cache -f >/dev/null 2>&1
else
    echo "    WARNING: could not download the Nerd Font"
fi
apt-get clean
EOF

echo "==> [3b/6] Installing the LARP AI/ML toolkit (tools/install-toolkit.sh)"
# Cached: runs only the first time, or after you change install-toolkit.sh.
# To force it again: touch a change, or delete work/chroot/.toolkit-done
if [ ! -f "$CHROOT/.toolkit-done" ] || [ "$HERE/tools/install-toolkit.sh" -nt "$CHROOT/.toolkit-done" ]; then
    cp "$HERE/tools/install-toolkit.sh" "$CHROOT/tmp/install-toolkit.sh"
    chroot "$CHROOT" bash /tmp/install-toolkit.sh
    rm -f "$CHROOT/tmp/install-toolkit.sh"
    touch "$CHROOT/.toolkit-done"
else
    echo "    toolkit already installed (cached). Delete work/chroot/.toolkit-done to redo."
fi

echo "==> [4/6] Applying LARP branding and rules"
# OS identity: this is what tools like neofetch / hostnamectl read
cat > "$CHROOT/etc/os-release" <<EOF
NAME="$OS_NAME"
PRETTY_NAME="$OS_NAME $OS_VERSION"
ID=$OS_ID
ID_LIKE="ubuntu debian"
VERSION="$OS_VERSION"
VERSION_ID="$OS_VERSION"
UBUNTU_CODENAME=$SUITE
VERSION_CODENAME=$SUITE
HOME_URL="https://github.com/"
EOF
cp "$HERE/branding/issue" "$CHROOT/etc/issue"
cp "$HERE/branding/larp-welcome.sh" "$CHROOT/etc/profile.d/larp-welcome.sh"
cat >> "$CHROOT/etc/skel/.bashrc" <<'EOF2'

# LARP prompt
PS1='\[\033[1;32m\]\u@larp\[\033[0m\]:\[\033[1;36m\]\w\[\033[0m\]\$ '
EOF2
touch "$CHROOT/etc/skel/.sudo_as_admin_successful"   # hide Ubuntu's sudo hint
rm -f "$CHROOT"/etc/update-motd.d/* "$CHROOT/etc/legal"

# Live session user (casper creates it at boot)
cat > "$CHROOT/etc/casper.conf" <<EOF
export USERNAME="$USERNAME"
export USERFULLNAME="LARP User"
export HOST="$OS_ID"
export BUILD_SYSTEM="Ubuntu"
export FLAVOUR="$OS_NAME"
EOF

# Rule: log in automatically on the screen and on the serial console
for tty in getty@tty1 serial-getty@ttyS0; do
    mkdir -p "$CHROOT/etc/systemd/system/$tty.service.d"
    cat > "$CHROOT/etc/systemd/system/$tty.service.d/autologin.conf" <<EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin $USERNAME %I \$TERM
EOF
done

# Rule: NetworkManager manages ALL network cards (Ubuntu's default only manages Wi-Fi)
mkdir -p "$CHROOT/etc/NetworkManager/conf.d"
touch "$CHROOT/etc/NetworkManager/conf.d/10-globally-managed-devices.conf"
cat > "$CHROOT/etc/NetworkManager/conf.d/larp.conf" <<EOF2
[main]
plugins=keyfile
rc-manager=file
dns=default
[keyfile]
unmanaged-devices=none
EOF2

# Rule: NetworkManager owns DNS: resolv.conf is a plain file it rewrites
rm -f "$CHROOT/etc/resolv.conf"; : > "$CHROOT/etc/resolv.conf"

# Boot splash: LARP logo + pulsing dots (branding/plymouth)
mkdir -p "$CHROOT/usr/share/plymouth/themes/larp"
cp "$HERE"/branding/plymouth/* "$CHROOT/usr/share/plymouth/themes/larp/"
echo "FRAMEBUFFER=y" > "$CHROOT/etc/initramfs-tools/conf.d/splash"
printf '[Daemon]\nTheme=larp\n' > "$CHROOT/etc/plymouth/plymouthd.conf"
chroot "$CHROOT" update-alternatives --install /usr/share/plymouth/themes/default.plymouth \
    default.plymouth /usr/share/plymouth/themes/larp/larp.plymouth 300 >/dev/null
chroot "$CHROOT" update-alternatives --set default.plymouth \
    /usr/share/plymouth/themes/larp/larp.plymouth >/dev/null

# Stage 3/6: LARP desktop  (branding/desktop = scripts, desktop2 = premium UI)
D="$HERE/branding/desktop"; D2="$HERE/branding/desktop2"
SK="$CHROOT/etc/skel"
mkdir -p "$CHROOT/usr/share/larp" "$CHROOT/usr/share/themes/LARP/openbox-3" \
         "$SK/.config/openbox" "$SK/.config/alacritty" "$SK/.config/picom" \
         "$SK/.config/polybar" "$SK/.config/rofi" "$SK/.config/dunst" "$SK/.config/gtk-3.0"
# shared scripts / terminal / browser / hacking menu
cp "$D2/wallpaper.png"  "$CHROOT/usr/share/larp/wallpaper.png"
cp "$D2/themerc"        "$CHROOT/usr/share/themes/LARP/openbox-3/themerc"
cp "$D/openbox/menu.xml" "$SK/.config/openbox/menu.xml"
cp "$D/alacritty.toml"  "$SK/.config/alacritty/alacritty.toml"
cp "$D/bash_profile"    "$SK/.bash_profile"
install -m 755 "$D/larp-browser" "$CHROOT/usr/local/bin/larp-browser"
install -m 755 "$D/larp-term"    "$CHROOT/usr/local/bin/larp-term"
# premium UI: compositor, bar, launcher, notifications, theme
cp "$D2/picom.conf"     "$SK/.config/picom/picom.conf"
cp "$D2/polybar/config.ini"  "$SK/.config/polybar/config.ini"
install -m 755 "$D2/polybar/larp-bar.sh" "$SK/.config/polybar/larp-bar.sh"
install -m 755 "$D2/polybar/launch.sh"   "$SK/.config/polybar/launch.sh"
cp "$D2/rofi/config.rasi" "$SK/.config/rofi/config.rasi"
cp "$D2/rofi/larp.rasi"   "$SK/.config/rofi/larp.rasi"
install -m 755 "$D2/rofi/launch.sh"    "$SK/.config/rofi/launch.sh"
install -m 755 "$D2/rofi/powermenu.sh" "$SK/.config/rofi/powermenu.sh"
cp "$D2/dunst/dunstrc"    "$SK/.config/dunst/dunstrc"
cp "$D2/gtk3/settings.ini" "$SK/.config/gtk-3.0/settings.ini"
cp "$D2/gtk2/.gtkrc-2.0"  "$SK/.gtkrc-2.0"
cp "$D2/xinitrc"          "$SK/.xinitrc"
cp "$D2/Xresources"       "$SK/.Xresources"
# window manager: LARP theme, 4 desktops, keyboard shortcuts
sed -e 's|<name>Clearlooks</name>|<name>LARP</name>|' \
    -e '0,/<number>.*<\/number>/s|<number>.*</number>|<number>4</number>|' \
    -e 's|</keyboard>|KEYBINDS\n</keyboard>|' \
    "$CHROOT/etc/xdg/openbox/rc.xml" > "$SK/.config/openbox/rc.xml"
python3 - "$SK/.config/openbox/rc.xml" <<'PY'
import sys
f=sys.argv[1]; s=open(f).read()
kb='''  <keybind key="W-space"><action name="Execute"><command>sh ~/.config/rofi/launch.sh</command></action></keybind>
  <keybind key="W-Return"><action name="Execute"><command>alacritty</command></action></keybind>
  <keybind key="W-b"><action name="Execute"><command>larp-browser</command></action></keybind>
  <keybind key="W-q"><action name="Close"/></keybind>
  <keybind key="W-d"><action name="ToggleShowDesktop"/></keybind>
  <keybind key="Print"><action name="Execute"><command>sh -c 'maim -s | tee ~/larp-shot-$(date +%s).png | xclip -sel clip -t image/png; notify-send LARP "screenshot copied"'</command></action></keybind>
  <keybind key="W-Up"><action name="Maximize"/></keybind>
  <keybind key="W-Down"><action name="Iconify"/></keybind>
  <keybind key="W-Left"><action name="UnmaximizeFull"/><action name="MaximizeVert"/><action name="MoveResizeTo"><x>0</x><width>50%</width></action></keybind>
  <keybind key="W-Right"><action name="UnmaximizeFull"/><action name="MaximizeVert"/><action name="MoveResizeTo"><x>-0</x><width>50%</width></action></keybind>
  <keybind key="W-1"><action name="GoToDesktop"><to>1</to></action></keybind>
  <keybind key="W-2"><action name="GoToDesktop"><to>2</to></action></keybind>
  <keybind key="W-3"><action name="GoToDesktop"><to>3</to></action></keybind>
  <keybind key="W-4"><action name="GoToDesktop"><to>4</to></action></keybind>'''
open(f,'w').write(s.replace('KEYBINDS',kb))
PY
# let the logged-in user start the graphics server
printf 'allowed_users=anybody\nneeds_root_rights=auto\n' > "$CHROOT/etc/X11/Xwrapper.config"

# Auto-apply the desktop on upgrade, even when /home is persisted.
# A system template of just the desktop files, plus a login-time sync that
# refreshes the user's copy when the version changes (never touches engagements).
TPL="$CHROOT/usr/share/larp/skel/home"
mkdir -p "$TPL/.config"
cp -a "$SK/.config/openbox" "$SK/.config/alacritty" "$SK/.config/picom" \
      "$SK/.config/polybar" "$SK/.config/rofi" "$SK/.config/dunst" \
      "$SK/.config/gtk-3.0" "$TPL/.config/"
cp -a "$SK/.xinitrc" "$SK/.Xresources" "$SK/.gtkrc-2.0" "$SK/.bash_profile" "$TPL/"
echo "$OS_VERSION" > "$CHROOT/usr/share/larp/skel/VERSION"
cat > "$CHROOT/etc/profile.d/zz-larp-ui-sync.sh" <<'SYNC'
# Keep the LARP desktop in step with the installed version (persistence-safe).
case $- in *i*) : ;; *) return 2>/dev/null ;; esac
_sk=/usr/share/larp/skel
[ -r "$_sk/VERSION" ] || return 2>/dev/null
_sv=$(cat "$_sk/VERSION"); _uv=$(cat "$HOME/.larp-ui-version" 2>/dev/null)
if [ "$_sv" != "$_uv" ]; then
    cp -rT "$_sk/home" "$HOME" 2>/dev/null && echo "$_sv" > "$HOME/.larp-ui-version"
fi
SYNC

# LARP AI/ML helpers (copilot, dashboard, metrics logger)
mkdir -p "$CHROOT/usr/local/lib/larp"
install -m 755 "$HERE/tools/larp-ai.py"        "$CHROOT/usr/local/lib/larp/larp-ai.py"
install -m 755 "$HERE/tools/larp-dashboard.py" "$CHROOT/usr/local/lib/larp/larp-dashboard.py"
install -m 644 "$HERE/tools/larplog.py"        "$CHROOT/usr/local/lib/larp/larplog.py"
install -m 755 "$HERE/tools/larp-ship.py"      "$CHROOT/usr/local/lib/larp/larp-ship.py"
install -m 755 "$HERE/tools/larp-dedupe.py"    "$CHROOT/usr/local/lib/larp/larp-dedupe.py"

# #5 shared model cache: all tools read/write ONE weights dir (no duplicate downloads)
cat > "$CHROOT/etc/profile.d/zz-larp-cache.sh" <<'CACHE'
# LARP: one shared cache for model weights (Hugging Face, Ollama, Torch, LM Studio)
export LARP_CACHE="$HOME/.cache/larp-models"
mkdir -p "$LARP_CACHE" 2>/dev/null
export HF_HOME="$LARP_CACHE/huggingface"
export HUGGINGFACE_HUB_CACHE="$HF_HOME/hub"
export TRANSFORMERS_CACHE="$HF_HOME/hub"
export TORCH_HOME="$LARP_CACHE/torch"
export OLLAMA_MODELS="$LARP_CACHE/ollama"
CACHE

# LARP's own command: type `larp` (branding/larp)
install -m 755 "$HERE/branding/larp" "$CHROOT/usr/local/bin/larp"

# Rule: skip the ISO checksum check at boot (we don't ship md5sum.txt)
chroot "$CHROOT" systemctl mask casper-md5check.service >/dev/null 2>&1 || true

# Rebuild initramfs so casper's live-boot hooks are inside it
chroot "$CHROOT" update-initramfs -u >/dev/null 2>&1
cleanup

echo "==> [5/6] Packing filesystem (squashfs)"
rm -rf "$ISO_DIR"; mkdir -p "$ISO_DIR/casper" "$ISO_DIR/boot/grub"
cp "$CHROOT"/boot/vmlinuz-* "$ISO_DIR/casper/vmlinuz"
cp "$CHROOT"/boot/initrd.img-* "$ISO_DIR/casper/initrd"
mksquashfs "$CHROOT" "$ISO_DIR/casper/filesystem.squashfs" \
    -comp xz -e boot -noappend -quiet -no-progress >/dev/null
echo "$OS_NAME $OS_VERSION" > "$ISO_DIR/.disk-info"

mkdir -p "$ISO_DIR/boot/grub/themes/larp"
cp "$HERE"/branding/grub/* "$ISO_DIR/boot/grub/themes/larp/"
cat > "$ISO_DIR/boot/grub/grub.cfg" <<EOF
set timeout=5
set default=0

# LARP boot menu theme (branding/grub/theme.txt)
insmod all_video
insmod gfxterm
insmod gfxmenu
insmod png
set gfxmode=1024x768,auto
terminal_output gfxterm
set t=/boot/grub/themes/larp
loadfont \$t/DejaVuSansMono-14.pf2
loadfont \$t/DejaVuSansMono-16.pf2
loadfont \$t/DejaVuSansMono-Bold-16.pf2
set theme=\$t/theme.txt

menuentry "Start $OS_NAME $OS_VERSION" {
    linux /casper/vmlinuz boot=casper persistent quiet splash ---
    initrd /casper/initrd
}
menuentry "Safe mode (show boot messages)" {
    linux /casper/vmlinuz boot=casper nomodeset console=tty0 console=ttyS0 ---
    initrd /casper/initrd
}
EOF

echo "==> [6/6] Building ISO (boots on BIOS and UEFI)"
# free space: the final ISO needs room for another copy of the squashfs.
avail_kb=$(df -Pk "$(dirname "$OUT")" | awk 'NR==2{print $4}')
need_kb=$(du -sk "$ISO_DIR" | awk '{print $1}')
if [ "$avail_kb" -lt "$((need_kb + 1048576))" ]; then
    echo "    WARNING: low disk space ($((avail_kb/1024)) MB free) for a $((need_kb/1024)) MB image."
    echo "    Delete old ISOs to free space, e.g.:  rm $(dirname "$OUT")/larp-0.*.iso"
fi
rm -f "$OUT"
# The AI image's squashfs is >4 GB, past the normal ISO single-file limit.
# This wrapper forces ISO level 3 (multi-extent) so the big file is allowed, and
# sets the volume id. (Passing these via grub-mkrescue's "--" drops xorriso out of
# mkisofs mode, so we inject them through the wrapper instead.)
XW="$WORK/larp-xorriso.sh"
printf '#!/bin/sh\nexec xorriso "$@" -volid LARP -iso-level 3\n' > "$XW"; chmod +x "$XW"
if ! grub-mkrescue --xorriso="$XW" -o "$OUT" "$ISO_DIR"; then
    echo
    echo "ERROR: building the ISO failed."
    echo "  If it mentions disk space, free some and re-run (base + toolkit are cached, so it's quick)."
    exit 1
fi
echo
echo "Done: $OUT ($(du -h "$OUT" | cut -f1))"
