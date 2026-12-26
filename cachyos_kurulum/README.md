# CachyOS Tek Komutla Kurulum

Yeni kurulmuş bir CachyOS (KDE Plasma) sistemini tek komutla kendi sistemime çevirir.

## 1. Yalnız uygulamalar ve servisler

```bash
curl -fsSL https://raw.githubusercontent.com/kaankaltakkiran/Linux_notlarim/main/cachyos_kurulum/kur.sh | bash -s -- uygulamalar
```

## 2. Uygulamalar + kendi ayarlarım

```bash
curl -fsSL https://raw.githubusercontent.com/kaankaltakkiran/Linux_notlarim/main/cachyos_kurulum/kur.sh | bash -s -- tam
```

En başta sudo şifresini ve Zapret'i sorar, sonra hiçbir şey sormaz. Bitince bilgisayarı yeniden başlat.
Süre internet hızına bağlı, bir saati aşabilir; 10 GB kadar indirir, 35 GB kadar disk kullanır.
Bir şey kurulamazsa durmaz, sonda listeler. Aynı komutu yeniden çalıştırınca yalnız eksikleri dener.

| | uygulamalar | tam |
|---|---|---|
| Programlar, geliştirici araçları, oyun paketleri | ✅ | ✅ |
| Apache + PHP + Adminer, MariaDB, Docker, RabbitMQ, Valkey, libvirt, Waydroid | ✅ | ✅ |
| Alias'lar, fish/zsh/bash, Git, Alacritty, `servis`, `oturum` | | ✅ |
| KDE panelleri, kısayollar, tema, güç ve ekran kilidi ayarları | | ✅ |
| VS Code ayarları ve eklentileri; Cursor, Kiro, Antigravity ayarları | | ✅ |
| Türkçe klavye, Türkçe tarih/sayı biçimi, İstanbul saati | | ✅ |

Docker, MariaDB ve RabbitMQ kurulur ama açılışta başlamaz: `servis ac` (yalnız 2. kurulumda) ya da `sudo systemctl start docker`.

### Seçenekler

- `--zapret` / `--zapretsiz`: Zapret sorusunu atlar. Zapret internet sağlayıcısına göre bağlantıyı bozabilir;
  siteler açılmazsa kapat: `sudo systemctl disable --now zapret`
- `--gizli <dosya>`: şifreli SSH yedeğini geri yükler.

## SSH anahtarları

Repoda **yoktur**. Eski bilgisayarda şifreli yedek al, USB'de ya da kendi bulutunda sakla:

```bash
./yedekle.sh --gizli
```

Yeni bilgisayarda komutun sonuna ekle: `... | bash -s -- tam --gizli ~/Downloads/gizli.tar.gpg`

## Listeleri güncelleme

```bash
./yedekle.sh && git diff .
```

Paket listelerini ve ayarları bu bilgisayardan yeniler. Gizli bilgiye benzeyen bir şey bulursa durur.
Alınmasını istemediğin paketi `paketler/haric.txt` dosyasına yaz.

## Elle yapılacaklar

- **Hesap girişleri:** tarayıcılar, `gh auth login`, Claude, Bitwarden, Spotify…
- **Hopper:** depolarda yok, [hopperapp.com](https://www.hopperapp.com/) adresinden indirilir.
- **Windsurf:** AUR'dan kaldırılmış.
- **Canon LBP6030 yazıcı:** `cnrdrvcups-ufr2lt` artık AUR'da yok, sürücü Canon'un sitesinden alınır.
- **Ekran ölçeği ve Bluetooth ayarları:** makineye özel olduğu için alınmadı.
- **Güvenlik duvarı izinleri:** alınmadı. KDE Connect veya LocalSend bağlanmazsa izin ver.

Üzerine yazılan eski ayarlar `~/.kurulum-yedek/` içinde, kurulum kaydı `~/cachyos-kurulum.log` dosyasındadır.
