#!/usr/bin/env bash
# Bu bilgisayardaki paket listesini ve ayarları bu klasöre yazar.
#   ./yedekle.sh                   listeleri ve ayarları yeniler
#   ./yedekle.sh --gizli [dosya]   ~/.ssh klasörünü parolayla şifreler (repoya KOYMA)
set -euo pipefail

if [ "${1:-}" = --gizli ]; then
  hedef=${2:-$HOME/gizli.tar.gpg}
  [ -e "$hedef" ] && { echo "Zaten var, üzerine yazmıyorum: $hedef" >&2; exit 1; }
  umask 077
  tar -C "$HOME" -cf - .ssh | gpg --symmetric --cipher-algo AES256 --no-symkey-cache -o "$hedef"
  echo "Yazıldı: $hedef"
  echo "USB'de ya da kendi bulutunda sakla. Parolayı unutursan açılamaz."
  exit 0
fi
cd "$(dirname "${BASH_SOURCE[0]}")"

# --- Paketler -------------------------------------------------------------
haric=$(sed -E 's/#.*//; s/[[:space:]]+$//; /^$/d; s/[.+]/\\&/g; s/\*$/.*/; s/^.*$/^&$/' paketler/haric.txt)
suz() { grep -vE -f <(echo "$haric") || true; }
pacman -Qqen | suz > paketler/depo.txt
pacman -Qqem | suz > paketler/aur.txt
npm ls -g --depth=0 --parseable 2>/dev/null | sed -n 's|.*/node_modules/||p' | grep -vx npm | suz > paketler/npm.txt || true
code --list-extensions 2>/dev/null | sort > paketler/vscode.txt || true

# --- Ayarlar (yalnız burada yazılı dosyalar alınır) -----------------------
dosyalar=(
  .bashrc .bash_profile .zshrc .gitconfig .gtkrc-2.0
  .local/bin/servis .local/bin/oturum
  .config/fish/config.fish .config/fish/conf.d .config/fish/fish_variables
  .config/alacritty .config/fastfetch .config/micro .config/htop/htoprc
  .config/MangoHud .config/kate .config/mimeapps.list
  .config/gtk-3.0/settings.ini .config/gtk-4.0/settings.ini
  .local/share/plasma/plasmoids/Plasma.Flex.Hub
  .local/share/plasma/plasmoids/org.kde.plasma.resources-monitor
  ".local/share/plasma/look-and-feel/Old Version/metadata.json" ".local/share/plasma/look-and-feel/Old Version/contents/defaults"
  .config/autostart/arch-update-tray.desktop
  .config/Code/User/settings.json
  .config/Cursor/User/settings.json .config/Cursor/User/keybindings.json
  .config/Kiro/User/settings.json
  ".config/Antigravity IDE/User/settings.json" ".config/Antigravity IDE/User/keybindings.json"
)
# KDE dosyaları ayrı durur: açık oturum üzerine yazmasın diye ilk girişte uygulanır.
kde=(
  kdeglobals kwinrc plasmarc plasmashellrc plasma-localerc plasmanotifyrc kglobalshortcutsrc
  kcminputrc kxkbrc krunnerrc ksplashrc ksmserverrc kscreenlockerrc kded6rc kwalletrc
  powerdevilrc dolphinrc katerc konsolerc kactivitymanagerdrc kdedefaults
  plasma-org.kde.plasma.desktop-appletsrc
)
rm -rf ayarlar/ev ayarlar/kde; mkdir -p ayarlar/ev ayarlar/kde
for f in "${dosyalar[@]}"; do [ -e "$HOME/$f" ] && (cd "$HOME" && cp -rL --parents "$f" "$OLDPWD/ayarlar/ev/"); done
for f in "${kde[@]}"; do [ -e "$HOME/.config/$f" ] && cp -rL "$HOME/.config/$f" ayarlar/kde/; done

# --- Temizlik: kişisel izler, ekrana/makineye özel satırlar -----------------
EV=$HOME python3 - <<'PY'
import os, pathlib, re
ev = os.environ["EV"]
# Kabuk dosyalarında $HOME, diğerlerinde kur.sh'ın dolduracağı __HOME__ kullanılır.
kabuk = {"config.fish", ".bashrc", ".bash_profile", ".zshrc"}
def ini(metin, at_bolum=lambda b: False, at_satir=lambda b, s: False):
    cikti, bolum = [], ""
    for s in metin.splitlines():
        if s.startswith("["): bolum = s
        if at_bolum(bolum) or at_satir(bolum, s): continue
        cikti.append(s)
    return re.sub(r"\n{3,}", "\n\n", "\n".join(cikti)).strip() + "\n"
for p in pathlib.Path("ayarlar").rglob("*"):
    if not p.is_file(): continue
    try: t = p.read_text()
    except UnicodeDecodeError: continue
    if p.name in kabuk:
        t = re.sub(r"'" + re.escape(ev) + r"(/[^']*)'", r'"$HOME\1"', t).replace(ev, "$HOME")
    elif p.name == "fish_variables":
        t = "".join(s for s in t.splitlines(True) if ev not in s)
    else:
        t = t.replace(ev, "__HOME__")
    if p.name == "settings.json":
        t = "".join(s for s in t.splitlines(True) if not re.search(r'"(/tmp/|C:\\\\)', s))
        t = re.sub(r'\n\s*"kiroAgent\.trustedCommands": \[.*?\n  \],?', "", t, flags=re.S)
    if p.name == "kwinrc":
        t = ini(t, lambda b: b.startswith("[Tiling]") or b == "[Desktops]")
    if p.name == "kcminputrc":
        t = ini(t, lambda b: b.startswith("[Libinput]"))
    if p.name == "plasma-org.kde.plasma.desktop-appletsrc":
        # Masaüstündeki dosya adları ve ekran ölçüsüne bağlı yerleşim alınmaz.
        t = ini(t, at_satir=lambda b, s: re.match(r"(positions|changedPositions|lastResolution|ItemGeometries|SlidePaths|screenMapping|placeInfo|placeDisplayName)", s))
    if "ayarlar/kde/" in str(p):
        t = ini(t, lambda b: "Session:" in b, lambda b, s: re.match(r"(.*screens?: |performed=)", s))
    p.write_text(t)
PY

# --- Repo herkese açık: gizli bilgi kaçmasın --------------------------------
if grep -rnIiE 'BEGIN [A-Z ]*PRIVATE KEY|gh[pousr]_[A-Za-z0-9]{20}|github_pat_|sk-[A-Za-z0-9_-]{20}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30}|npm_[A-Za-z0-9]{30}|xox[abp]-|_authToken|(password|secret|api_?key|token)["'"'"']?[[:space:]]*[:=][[:space:]]*["'"'"']?[A-Za-z0-9/+_-]{12,}' ayarlar; then
  echo "DUR: yukarıdaki satırlar gizli bilgiye benziyor. Repoya göndermeden önce temizle." >&2
  exit 1
fi
wc -l paketler/{depo,aur,npm,vscode}.txt
echo "Tamam. 'git diff' ile bakıp gönderebilirsin."
