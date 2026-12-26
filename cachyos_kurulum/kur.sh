#!/usr/bin/env bash
# CachyOS (KDE) tek komutla kurulum — bkz. README.md
#   curl -fsSL <adres>/kur.sh | bash -s -- uygulamalar
#   curl -fsSL <adres>/kur.sh | bash -s -- tam
set -uo pipefail
export GIT_TERMINAL_PROMPT=0

REPO=${KURULUM_REPO:-kaankaltakkiran/Linux_notlarim}
ARSIV=${KURULUM_ARSIV:-https://github.com/$REPO/archive/refs/heads/main.tar.gz}
ZAPRET_SURUM=v72.13
ZAPRET_SHA=25c74e6c5f48963fa244c2955e76694a07c39447245a0457e2efdc74b3317e68
SUDOERS=/etc/sudoers.d/99-cachyos-kurulum
HATALAR=()

baslik() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
bilgi()  { printf '    %s\n' "$*"; }
hata()   { printf '\033[1;31m[!] %s\033[0m\n' "$*"; HATALAR+=("$*"); }
dene()   { local i; for i in 1 2 3; do "$@" && return 0; sleep $((i * 5)); done; return 1; }
liste()  { sed -E 's/#.*//; s/[[:space:]]//g; /^$/d' "$KLASOR/paketler/$1.txt"; }

kullanim() {
  cat <<'Y'
Kullanım: kur.sh uygulamalar|tam [seçenekler]
  uygulamalar        Programlar, geliştirici araçları ve servisler
  tam                Yukarıdakiler + kişisel ayarlar (alias, terminal, KDE, editörler)
  --zapret           Zapret'i sormadan kur
  --zapretsiz        Zapret'i sormadan atla
  --gizli <dosya>    yedekle.sh --gizli ile alınan SSH yedeğini geri yükle
Y
}

bitir() {
  [ -n "${GECICI:-}" ] && rm -rf "$GECICI"
  sudo -n rm -f "$SUDOERS" 2>/dev/null
}

# --- Başlangıç: bütün sorular burada, sonrasında soru yok ---------------------
hazirlik() {
  [ "$EUID" -ne 0 ] || { echo "Normal kullanıcıyla çalıştır, sudo ile değil." >&2; exit 1; }
  grep -q '^ID=cachyos' /etc/os-release || { echo "Bu betik yalnız CachyOS içindir." >&2; exit 1; }
  [ -z "$GIZLI" ] || [ -r "$GIZLI" ] || { echo "Dosya okunamıyor: $GIZLI" >&2; exit 1; }
  trap bitir EXIT; trap 'exit 130' INT TERM HUP
  GECICI=$(mktemp -d)

  echo "CachyOS kurulumu: $MOD"
  sudo -v </dev/tty || { echo "sudo şifresi alınamadı." >&2; exit 1; }
  if [ -z "$ZAPRET" ]; then
    read -rp "Zapret (DPI aşma) kurulsun mu? [e/H] " ZAPRET </dev/tty || ZAPRET=h
  fi
  if [ -n "$GIZLI" ]; then
    local parola i
    for i in 1 2 3; do
      read -rsp "SSH yedeğinin parolası: " parola </dev/tty; echo
      gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 -d "$GIZLI" 3<<<"$parola" \
        >"$GECICI/gizli.tar" 2>/dev/null && break
      rm -f "$GECICI/gizli.tar"; echo "Parola yanlış ya da dosya bozuk."
    done
    [ -s "$GECICI/gizli.tar" ] || exit 1
  fi

  # Uzun kurulumda yeniden şifre sormasın diye geçici izin. Betik biterken silinir;
  # elektrik kesilse bile NOTAFTER sayesinde 8 saat sonra geçersizdir.
  local kural="$USER ALL=(ALL:ALL) NOTAFTER=$(date -u -d '+8 hours' +%Y%m%d%H%M%SZ) NOPASSWD: ALL"
  echo "$kural" >"$GECICI/sudoers"
  sudo visudo -cqf "$GECICI/sudoers" && sudo install -m 440 "$GECICI/sudoers" "$SUDOERS" \
    || { echo "Geçici sudo izni oluşturulamadı." >&2; exit 1; }

  # Betik çalıştığı sürece uykuya geçmesin; betik bitince kendiliğinden kapanır.
  sudo -n systemd-inhibit --what=idle:sleep --who=kurulum --why="CachyOS kurulumu" \
    sh -c "while kill -0 $$ 2>/dev/null; do sleep 5; done" </dev/null >/dev/null 2>&1 &
  exec > >(tee -a "$HOME/cachyos-kurulum.log") 2>&1
  bilgi "Buradan sonra soru yok. Kayıt: ~/cachyos-kurulum.log"

  # curl ile çalıştıysa listeleri ve ayarları indir; klasörden çalıştıysa oradakini kullan.
  KLASOR=$(cd "$(dirname "${BASH_SOURCE[0]:-/yok/yok}")" 2>/dev/null && pwd)
  if [ ! -f "$KLASOR/paketler/depo.txt" ]; then
    dene curl -fsSL "$ARSIV" -o "$GECICI/repo.tgz" && tar -xzf "$GECICI/repo.tgz" -C "$GECICI" \
      || { echo "Kurulum dosyaları indirilemedi." >&2; exit 1; }
    KLASOR=$(dirname "$(find "$GECICI" -path '*/cachyos_kurulum/kur.sh' | head -1)")
    [ -f "$KLASOR/paketler/depo.txt" ] || { echo "İndirilen arşivde kurulum dosyaları yok." >&2; exit 1; }
  fi
}

# --- Paketler ------------------------------------------------------------------
# --ask 4: "çakışan paket kaldırılsın mı?" sorusuna evet der (--noconfirm tek başına hayır der)
# İlerleme çubukları ekrana, hatalar ekranla birlikte kayda gider.
pac() { sudo pacman --config "$GECICI/pacman.conf" --noconfirm --needed --ask 4 "$@" >/dev/tty; }
# CachyOS'ta indirme zaman aşımı kapalı: kopan bağlantı sonsuza dek bekletir. Yalnız bu
# kurulum için açılır; ölü bağlantıda pacman sıradaki aynaya geçer.
pac_ayari() { sed '/^DisableDownloadTimeout/d' /etc/pacman.conf >"$GECICI/pacman.conf"; }

paketler() {
  baslik "Depolar ve sistem güncellemesi"
  pac_ayari
  if ! grep -q '^\[chaotic-aur\]' /etc/pacman.conf; then
    local a=EF925EA60F33D0CB85C44AD13056513887B78AEB u=https://cdn-mirror.chaotic.cx/chaotic-aur
    if sudo pacman-key --add "$KLASOR/paketler/chaotic-aur.asc" && sudo pacman-key --lsign-key $a \
       && dene pac -U "$u/chaotic-keyring.pkg.tar.zst" "$u/chaotic-mirrorlist.pkg.tar.zst"; then
      printf '\n[chaotic-aur]\nInclude = /etc/pacman.d/chaotic-mirrorlist\n' | sudo tee -a /etc/pacman.conf >/dev/null
    else
      hata "Chaotic-AUR eklenemedi; oradaki paketler AUR'dan denenecek"
    fi
    pac_ayari
  fi
  dene pac -Syu || hata "Sistem güncellemesi tamamlanamadı"

  # DKMS modülleri (VirtualBox) kurulu her çekirdeğin başlık dosyalarını ister.
  local cekirdek basliklar=() p istenen=() aur=()
  for cekirdek in $(cat /usr/lib/modules/*/pkgbase 2>/dev/null | sort -u); do basliklar+=("$cekirdek-headers"); done

  baslik "Depo paketleri"
  # Depodan kalkmış tek bir ad bütün işlemi durdurmasın: önce var olanları ayır.
  pacman -Slq | sort -u >"$GECICI/depoda"
  while read -r p; do
    if grep -qxF -- "$p" "$GECICI/depoda"; then istenen+=("$p"); else aur+=("$p"); fi
  done < <(printf '%s\n' "${basliklar[@]}"; liste depo)
  if ! dene pac -S "${istenen[@]}"; then
    bilgi "Toplu kurulum olmadı, paketler tek tek deneniyor"
    for p in $(pacman -T "${istenen[@]}"); do pac -S "$p"; done
  fi

  baslik "AUR paketleri"
  command -v paru >/dev/null || pac -S paru
  mapfile -t aur < <(printf '%s\n' "${aur[@]}" $(liste aur) | sed '/^$/d')
  local AUR=(paru --config "$GECICI/pacman.conf" -S --needed --noconfirm --skipreview --removemake --cleanafter --mflags --nocheck)
  "${AUR[@]}" "${aur[@]}"
  for p in $(pacman -T "${aur[@]}"); do bilgi "Yeniden deneniyor: $p"; "${AUR[@]}" "$p"; done

  for p in $(pacman -T "${istenen[@]}" "${aur[@]}"); do hata "Paket kurulamadı: $p"; done
}

# --- Depoda olmayan geliştirici araçları ------------------------------------------
araclar() {
  baslik "Geliştirici araçları"
  export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"
  mkdir -p "$HOME/.local/bin" "$HOME/.npm-global"
  npm config set prefix "$HOME/.npm-global" --location=user
  local p
  for p in $(liste npm); do
    [ -d "$HOME/.npm-global/lib/node_modules/$p" ] || dene npm install -g --no-fund --no-audit "$p" || hata "npm: $p"
  done
  betikle() { # ad, komut, adres, [bağımsız değişkenler]
    local ad=$1 komut=$2 adres=$3; shift 3
    command -v "$komut" >/dev/null && return
    dene curl -fsSL "$adres" -o "$GECICI/$komut.sh" && bash "$GECICI/$komut.sh" "$@" </dev/null
    command -v "$komut" >/dev/null || hata "$ad kurulamadı"
  }
  betikle "Claude Code" claude https://claude.ai/install.sh
  betikle "Antigravity CLI" agy https://antigravity.google/cli/install.sh
  betikle "Kiro CLI" kiro-cli https://cli.kiro.dev/install --force
  betikle "Herdr" herdr https://herdr.dev/install.sh
  composer global require --no-interaction --quiet laravel/installer || hata "Laravel installer"
  if [ ! -s "$HOME/.sdkman/bin/sdkman-init.sh" ]; then
    dene curl -fsSL https://get.sdkman.io -o "$GECICI/sdkman.sh" && bash "$GECICI/sdkman.sh" </dev/null
  fi
  (set +u; source "$HOME/.sdkman/bin/sdkman-init.sh"; [ -d "$HOME/.sdkman/candidates/maven/current" ] || sdk install maven </dev/null) \
    || hata "SDKMAN / Maven"
}

# --- Servisler ---------------------------------------------------------------------
servisler() {
  baslik "Servisler"
  local s g
  if ! sudo test -d /var/lib/mysql/mysql; then
    sudo mariadb-install-db --user=mysql --basedir=/usr --datadir=/var/lib/mysql >/dev/null || hata "MariaDB hazırlanamadı"
  fi

  # PHP: ana php.ini'ye dokunma, yalnız farkları ayrı dosyada tut.
  sudo tee /etc/php/conf.d/99-kurulum.ini >/dev/null <<'Y'
extension=mysqli
extension=pdo_mysql
opcache.jit_buffer_size=128M
opcache.jit=tracing
Y
  # Apache + PHP + Adminer
  local h=/etc/httpd/conf/httpd.conf
  sudo sed -i -E 's/^LoadModule mpm_event_module/#&/; s/^#(LoadModule unique_id_module)/\1/' $h
  sudo tee /etc/httpd/conf/extra/kurulum-php.conf >/dev/null <<'Y'
LoadModule mpm_prefork_module modules/mod_mpm_prefork.so
LoadModule php_module modules/libphp.so
AddHandler php-script php
Include conf/extra/php_module.conf
<Directory "/srv/http/adminer">
    AllowOverride All
    Require all granted
</Directory>
Y
  grep -Eq 'kurulum-php.conf|^LoadModule php_module' $h || echo 'Include conf/extra/kurulum-php.conf' | sudo tee -a $h >/dev/null
  sudo mkdir -p /srv/http/adminer
  [ -s /srv/http/adminer/index.php ] || {
    dene curl -fsSL https://www.adminer.org/latest.php -o "$GECICI/adminer.php" \
      && sudo install -o http -g http -m 644 "$GECICI/adminer.php" /srv/http/adminer/index.php || hata "Adminer indirilemedi"; }
  sudo chown "$USER:$USER" /srv/http
  sudo apachectl configtest || hata "Apache ayarı hatalı"

  [ -e /etc/docker/daemon.json ] || {
    sudo mkdir -p /etc/docker; echo '{"dns":["1.1.1.1","8.8.8.8"]}' | sudo tee /etc/docker/daemon.json >/dev/null; }
  sudo mkdir -p /etc/systemd/system/docker.service.d
  printf '[Service]\nTimeoutStopSec=30\n' | sudo tee /etc/systemd/system/docker.service.d/timeout.conf >/dev/null
  sudo systemctl daemon-reload

  # Docker, MariaDB ve RabbitMQ bilerek açılışa eklenmez: 'servis ac' ile açılır.
  for s in httpd valkey libvirtd waydroid-container bluetooth cups avahi-daemon ufw bpftune fstrim.timer; do
    sudo systemctl enable "$s" || hata "Servis açılamadı: $s"
  done
  systemctl --user disable docker-desktop 2>/dev/null # açılışta kendiliğinden başlamasın
  for g in docker libvirt vboxusers video audio lp uucp; do
    getent group $g >/dev/null && sudo usermod -aG $g "$USER"
  done
  sudo chsh -s /usr/bin/fish "$USER"
}

waydroid_kur() { # en büyük indirme, bu yüzden en sonda
  [ -s /var/lib/waydroid/waydroid.cfg ] && return
  baslik "Waydroid Android imajı (yaklaşık 1 GB)"
  dene sudo timeout 45m waydroid init -s GAPPS >/dev/tty || hata "Waydroid imajı indirilemedi (sonra: sudo waydroid init -s GAPPS)"
}

zapret_kur() {
  baslik "Zapret"
  if [ ! -d /opt/zapret ]; then
    # Hazır olana kadar geçici adla durur; yarım kalırsa sonraki çalıştırma baştan kurar.
    local z=/opt/zapret-$ZAPRET_SURUM
    dene curl -fsSL "https://github.com/bol-van/zapret/releases/download/$ZAPRET_SURUM/zapret-$ZAPRET_SURUM.tar.gz" -o "$GECICI/zapret.tgz" \
      && echo "$ZAPRET_SHA  $GECICI/zapret.tgz" | sha256sum -c --quiet \
      && sudo tar -xzf "$GECICI/zapret.tgz" -C /opt --no-same-owner \
      && sudo "$z/install_bin.sh" && sudo cp "$z/config.default" "$z/config" \
      && sudo sed -i -E 's/^#?FWTYPE=.*/FWTYPE=nftables/; s/^NFQWS_ENABLE=.*/NFQWS_ENABLE=1/; s/^DISABLE_IPV6=.*/DISABLE_IPV6=1/; s/^FLOWOFFLOAD=.*/FLOWOFFLOAD=none/' "$z/config" \
      && printf '\nNFQWS_OPT="--dpi-desync=fake --dpi-desync-ttl=3"\n' | sudo tee -a "$z/config" >/dev/null \
      && sudo mv "$z" /opt/zapret || { hata "Zapret kurulamadı"; return; }
  fi
  sudo cp /opt/zapret/init.d/systemd/{zapret.service,zapret-list-update.service,zapret-list-update.timer} /etc/systemd/system/
  printf '[Resolve]\nDNS=1.1.1.1 1.0.0.1 2606:4700:4700::1111 2606:4700:4700::1001\nDNSOverTLS=yes\n' | sudo tee /etc/systemd/resolved.conf >/dev/null
  sudo systemctl daemon-reload
  if sudo systemctl enable systemd-resolved && sudo systemctl restart systemd-resolved; then
    sudo ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
  else
    hata "DNS ayarı (systemd-resolved)"
  fi
  sudo systemctl enable zapret zapret-list-update.timer || hata "Zapret servisi açılamadı"
}

# --- Kişisel ayarlar ------------------------------------------------------------------
YEDEK=$HOME/.kurulum-yedek/$(date +%Y%m%d-%H%M%S)
yerlestir() { # kaynak klasör, hedef klasör: eskisini yedekle, yenisini yaz
  local f
  while IFS= read -r -d '' f; do
    mkdir -p "$2/$(dirname "$f")"
    if [ -e "$2/$f" ]; then mkdir -p "$YEDEK/$(dirname "$f")"; cp -a "$2/$f" "$YEDEK/$f"; fi
    LC_ALL=C sed "s|__HOME__|$HOME|g" "$1/$f" >"$2/$f" || hata "Ayar yazılamadı: $f"
  done < <(cd "$1" && find . -type f -printf '%P\0')
}

ayarlar() {
  baslik "Kişisel ayarlar"
  yerlestir "$KLASOR/ayarlar/ev" "$HOME"
  chmod +x "$HOME/.local/bin/servis" "$HOME/.local/bin/oturum"

  # Açık KDE oturumu çıkarken kendi ayarını geri yazar. Bu yüzden KDE dosyaları
  # bir sonraki girişte, masaüstü yüklenmeden önce yerine konur ve betik kendini siler.
  local b=$HOME/.local/share/cachyos-kurulum/kde e=$HOME/.config/plasma-workspace/env/cachyos-kurulum.sh
  rm -rf "$b"; mkdir -p "$b" "$(dirname "$e")"
  yerlestir "$KLASOR/ayarlar/kde" "$b"
  cat >"$e" <<'Y'
_k="$HOME/.local/share/cachyos-kurulum/kde"
if [ -d "$_k" ]; then
  _y="$HOME/.kurulum-yedek/kde-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$_y"
  for _f in "$_k"/*; do [ -e "$HOME/.config/${_f##*/}" ] && cp -a "$HOME/.config/${_f##*/}" "$_y/"; done
  cp -r "$_k"/. "$HOME/.config/" && rm -rf "$_k"
fi
rm -f "$HOME/.config/plasma-workspace/env/cachyos-kurulum.sh"
unset _k _y _f
Y

  sudo sed -i -E 's/^#(tr_TR\.UTF-8|en_US\.UTF-8)/\1/' /etc/locale.gen && sudo locale-gen >/dev/null || hata "Yerel ayar üretilemedi"
  printf 'LANG=en_US.UTF-8\n' | sudo tee /etc/locale.conf >/dev/null
  printf 'LC_%s=tr_TR.UTF-8\n' ADDRESS IDENTIFICATION MEASUREMENT MONETARY NAME NUMERIC PAPER TELEPHONE TIME | sudo tee -a /etc/locale.conf >/dev/null
  sudo localectl set-keymap --no-convert trq && sudo localectl set-x11-keymap --no-convert tr || hata "Klavye ayarlanamadı"
  sudo timedatectl set-timezone Europe/Istanbul || hata "Saat dilimi ayarlanamadı"

  local e kurulu; kurulu=$(code --list-extensions 2>/dev/null)
  for e in $(liste vscode); do
    grep -qixF "$e" <<<"$kurulu" || dene code --install-extension "$e" >/dev/null || hata "VS Code eklentisi: $e"
  done
}

ssh_geri() {
  baslik "SSH yedeği"
  mkdir -p "$GECICI/gizli" && tar -xf "$GECICI/gizli.tar" -C "$GECICI/gizli" .ssh || { hata "SSH yedeği açılamadı"; return; }
  [ -d "$HOME/.ssh" ] && { mkdir -p "$YEDEK"; cp -a "$HOME/.ssh" "$YEDEK/"; }
  mkdir -p "$HOME/.ssh" && cp -a "$GECICI/gizli/.ssh/." "$HOME/.ssh/" && chmod 700 "$HOME/.ssh" || hata "SSH yedeği yazılamadı"
}

main() {
  MOD=${1:-}; [ $# -gt 0 ] && shift
  ZAPRET=; GIZLI=
  case $MOD in uygulamalar|tam) ;; *) kullanim; exit 2 ;; esac
  while [ $# -gt 0 ]; do
    case $1 in
      --zapret) ZAPRET=e ;;
      --zapretsiz) ZAPRET=h ;;
      --gizli) GIZLI=${2:-}; [ -n "$GIZLI" ] || { kullanim; exit 2; }; shift ;;
      *) kullanim; exit 2 ;;
    esac; shift
  done
  hazirlik
  paketler
  araclar
  servisler
  [[ $ZAPRET == [eEyY]* ]] && zapret_kur
  [ "$MOD" = tam ] && ayarlar
  fish -c 'fish_add_path -U ~/.local/bin ~/.npm-global/bin ~/.config/composer/vendor/bin; true' || hata "fish PATH"
  [ -n "$GIZLI" ] && ssh_geri
  waydroid_kur

  if [ ${#HATALAR[@]} -eq 0 ]; then
    baslik "Kurulum eksiksiz tamamlandı. Bilgisayarı yeniden başlat."
    exit 0
  fi
  baslik "Kurulum bitti ama ${#HATALAR[@]} sorun var:"
  printf '    - %s\n' "${HATALAR[@]}"
  bilgi "Aynı komutu yeniden çalıştırırsan yalnız eksikler denenir."
  exit 1
}

main "$@" </dev/null; exit $?
