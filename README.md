# Signage — Kurulum

Signage dijital tabela sistemini yeni bir sunucuya **tek komutla** kuran etkileşimli kurulum betiği. Betik size adım adım sorular sorar, cevaplarınıza göre sunucuyu hazırlar ve sistemi çalışır halde teslim eder.

```bash
curl -fsSL https://raw.githubusercontent.com/Rage0007/signage-installer/main/install.sh | sudo bash
```

> Bu depo yalnızca kurulum betiğini içerir. Uygulamanın kendisi özel (private) bir depodadır ve kurulum sırasında, sizin vereceğiniz bir erişim anahtarıyla indirilir.

---

## İçindekiler

- [Başlamadan önce](#başlamadan-önce)
- [GitHub erişim anahtarı](#github-erişim-anahtarı)
- [Kurulum](#kurulum)
- [Kurulum sırasında sorulanlar](#kurulum-sırasında-sorulanlar)
- [Kurulumdan sonra](#kurulumdan-sonra)
- [Ekranların bağlanması](#ekranların-bağlanması)
- [Güncelleme ve bakım](#güncelleme-ve-bakım)
- [Dosyalar nerede?](#dosyalar-nerede)
- [Sorun giderme](#sorun-giderme)
- [Kaldırma](#kaldırma)

---

## Başlamadan önce

### Sunucu

| | En az | Önerilen |
|---|---|---|
| İşletim sistemi | Debian 12 / Ubuntu 22.04 | Debian 13 / Ubuntu 24.04 |
| İşlemci | 2 çekirdek | 4 çekirdek (video dönüştürme hızlanır) |
| Bellek | 2 GB | 3-4 GB |
| Disk | 30 GB | Sistem için 30 GB + medya için ayrı 100 GB ve üzeri |
| Mimari | x86_64 veya arm64 | |

Proxmox, VMware, Hyper-V sanal makinesi ya da fiziksel bir sunucu kullanılabilir. Sunucu **kurulum sırasında internete** erişebilmelidir. Kurulumdan sonra internet bağlantısı gerekmez.

### Ağ

- **Sunucuya statik IP verin.** Ekranlar sunucuya IP adresiyle bağlanır. Bu adres değişirse bütün ekranlarda yeniden ayar yapmak gerekir. DHCP kullanıyorsanız adresi DHCP sunucusunda rezerve edin.
- Ekranlar ile yöneticiler farklı ağlardaysa (ör. ekranlar misafir Wi-Fi'da), sunucuya her iki ağda da birer IP verin.

| Bağlantı | Port | Gerekli mi |
|---|---|---|
| Ekranlar → sunucu | TCP 80 | Evet |
| Yöneticiler → sunucu | TCP 80 | Evet |
| Sunucu → Android kutular | TCP 5555 (adb) | Uzaktan kontrol ve cihaz yönetimi için |
| Sunucu → Samsung ekranlar | TCP 1515 (MDC), 8001 | Samsung ekranları panelden yönetmek için |

> **Güvenlik:** adb (5555) ve MDC (1515) portları, yalnızca sunucunun erişebileceği şekilde kısıtlanmalıdır. Misafir ağında istemci yalıtımı (client isolation) ya da bir güvenlik duvarı kuralı bunun için yeterlidir.

### Hazırlanması gerekenler

- [ ] Sunucuya root (ya da sudo) erişimi
- [ ] Sunucunun ekranlara görünecek IP adresi
- [ ] [GitHub erişim anahtarı](#github-erişim-anahtarı) (5 dakikada alınır)

---

## GitHub erişim anahtarı

Uygulama kodu özel bir depoda olduğu için kurulum betiği, kodu indirmek üzere **salt okunur** bir erişim anahtarı (token) ister. Anahtar sunucuya kaydedilmez, yalnızca indirme sırasında kullanılır.

1. GitHub'a `Rage0007` hesabıyla girin ve şu adrese gidin: **https://github.com/settings/personal-access-tokens/new**
   (Menüden: Settings → Developer settings → Personal access tokens → **Fine-grained tokens** → Generate new token)
2. Formu şöyle doldurun:

   | Alan | Değer |
   |---|---|
   | Token name | `signage-kurulum` |
   | Expiration | 30 gün (kurulumlar ve güncellemeler için; süresi dolunca yenisi alınır) |
   | Repository access | **Only select repositories** → `Rage0007/signage` |
   | Permissions → Repository permissions → **Contents** | **Read-only** |

   Diğer izinlere dokunmayın.
3. **Generate token** düğmesine basın. `github_pat_…` ile başlayan anahtarı kopyalayın. Anahtar yalnızca bir kez gösterilir, şifre yöneticinize kaydedin.

Bu anahtarla yalnızca `signage` deposu okunabilir. Hesabınızdaki başka hiçbir şeye erişim vermez. Anahtar ele geçirilirse aynı sayfadan **Revoke** ile iptal edin.

---

## Kurulum

1. Sunucuya SSH ile ya da Proxmox/VMware konsolundan **root** veya sudo yetkili bir kullanıcıyla bağlanın.
2. Şu komutu yapıştırıp Enter'a basın:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/Rage0007/signage-installer/main/install.sh | sudo bash
   ```

   Sunucuda `curl` yoksa (bazı minimal kurulumlarda olmaz) önce şunu çalıştırın: `apt update && apt install -y curl`. Root olarak bağlandıysanız `sudo` yazmanıza gerek yoktur.
3. Soruları cevaplayın. Köşeli parantez içinde gösterilen değer varsayılandır, kabul etmek için yalnızca **Enter**'a basın.
4. Kurulum bitince ekranda panel adresi ve sonraki adımlar görünür.

Kurulum, Android APK derlemesi hariç **5-15 dakika** sürer. Sürenin büyük kısmı ilk Docker imajı derlemesidir. APK derlemesi de seçilirse ilk seferde buna 10-15 dakika daha eklenir.

### Kurulum ekranından örnek

```
  Signage kurulumu
  Depo: Rage0007/signage (main)  ·  Kurulum dizini: /srv/signage

━━ 1. Sistem kontrolü
   ✓ İşletim sistemi: Debian GNU/Linux 13 (trixie)
   ✓ Mimari: x86_64
   ✓ Bellek: 3072 MB

━━ 2. Ayarlar
   ? Panelin adı (sol menüde ve giriş ekranında görünür) [Signage]: Grand Hotel Signage
   ✓ Panel adı: Grand Hotel Signage
   Ekranların (oynatıcıların) sunucuya bağlanacağı IP adresini seçin.
   Sunucunun ekranlara görünen adresi:
     1) 192.168.50.10  ens18
     2) 10.20.0.5  ens19
     3) Başka bir adres yazacağım
   ? Seçiminiz [1]:
   ✓ Sunucu adresi: 192.168.50.10
   ? Panel ve oynatıcılar için HTTP portu [80]:
   …
```

---

## Kurulum sırasında sorulanlar

Betik aşağıdaki adımları sırayla yürütür. Her adımda ne yapıldığını ekrana yazar.

| # | Adım | Sorulan | Ne yapılır |
|---|---|---|---|
| 1 | **Sistem kontrolü** | — | İşletim sistemi, mimari ve bellek kontrol edilir. Eksik temel araçlar kurulur. |
| 2 | **Ayarlar** | Panel adı, sunucu IP'si, HTTP portu, veri dizini, saat dilimi | IP'ler listelenir. DHCP'den alınmış bir adres seçilirse uyarı verilir. Port doluysa ve veri diskinde yer azsa bildirilir. |
| 3 | **Docker** | Docker kurulsun mu? | Docker yoksa resmi betikle (get.docker.com) kurulur ve servis başlatılır. |
| 4 | **GitHub erişimi** | Token | Token'ın depoyu okuyabildiği doğrulanır. Hatalıysa tekrar sorulur. |
| 5 | **Uygulama** | — | Kod indirilir, Docker imajı derlenir, konteyner başlatılır, uygulamanın açılması beklenir. |
| 6 | **Güvenlik duvarı** | Port açılsın mı? | Yalnızca `ufw` etkinse sorulur. |
| 7 | **Yayın kullanıcısı** | `signage` kullanıcısı oluşturulsun mu? Parola | Geliştirme bilgisayarından `deploy.sh` ile güncelleme yapılacaksa gerekir. Güncellemeleri yalnızca bu betikle yapacaksanız "h" diyebilirsiniz. |
| 8 | **Otomatik yedek** | Kurulsun mu? | Her gece 03:30'da veritabanının tutarlı bir kopyası alınır (haftanın her günü için bir dosya, toplam 7 yedek). |
| 9 | **Android APK** | Derlensin mi? | Oynatıcı uygulaması, varsayılan sunucusu bu sunucu olacak şekilde derlenir ve yeni bir imza anahtarı üretilir. |

Ayarlar şunlardır:

| Ayar | Varsayılan | Açıklama |
|---|---|---|
| Panel adı | `Signage` | Sol menüde, giriş ekranında ve sekme başlığında görünen ad (ör. `Grand Hotel Signage`). |
| Sunucu adresi | — | Ekranların bağlanacağı IP. Samsung ekranlara ve APK'ya bu adres yazılır. |
| HTTP portu | `80` | 80 dışında bir port seçilirse tüm adreslerin sonuna `:port` eklenmelidir. |
| Veri dizini | `/srv/signage/data` | Veritabanı ve medya burada tutulur. Ayrı bir disk bağlamanız önerilir. |
| Saat dilimi | `Europe/Istanbul` | Ekran zamanlamaları bu saate göre çalışır. |

---

## Kurulumdan sonra

### 1. İlk giriş

Tarayıcıda kurulumun sonunda gösterilen adresi açın (ör. `http://192.168.50.10/`). İlk ekranda oluşturduğunuz hesap **süper yönetici** olur. Bu hesap tüm şirketleri ve ayarları yönetir, güçlü bir parola seçin.

### 2. Tesisin tanımlanması

1. **Şirketler** sayfasından tesisi (şirketi) oluşturun.
2. Gerekirse departmanları ekleyin (ör. Lobi, Restoran, Spa, Animasyon).
3. Sol üstteki şirket seçiciyle yeni şirkete geçin.
4. **Kullanıcılar** sayfasından tesisin yöneticisini ve diğer kullanıcıları ekleyin:
   - **Admin:** Ekranları, kullanıcıları ve içeriği yönetir.
   - **Editor:** Medya, playlist ve tema düzenler.
   - **Viewer:** Yalnızca görüntüler.

   Bir departmana bağlanan kullanıcı yalnızca o departmanın ekranlarını görür.

### 3. İlk içerik

1. **Medya** sayfasından görsel ve video yükleyin.
2. **Playlist** oluşturup medyaları ekleyin.
3. İsterseniz **Temalar** sayfasında hazır otel şablonlarından (karşılama, Wi-Fi, menü, spa, etkinlik programı…) tasarım yapın ve playlist'e ekleyin.

### 4. Önemli dosyaların yedeklenmesi

APK derlendiyse **imza anahtarını hemen sunucu dışına yedekleyin**:

```bash
# kendi bilgisayarınızda:
scp -r root@192.168.50.10:/srv/signage/secrets ./signage-secrets-tesisadı
```

Bu anahtar kaybolursa kutulardaki oynatıcı uygulaması güncellenemez, her kutuda kaldırılıp yeniden kurulması gerekir. Yedeği şifreli bir yerde (şifre yöneticisi, şifreli USB) saklayın.

---

## Ekranların bağlanması

### Android kutular ve Android ekranlar

1. APK'yı bilgisayarınıza indirin:
   ```bash
   scp root@192.168.50.10:/srv/signage/apk/signage-player-*.apk .
   ```
2. APK'yı kutuya kurun (USB bellekle ya da `adb install signage-player-*.apk`).
3. Uygulamayı **bir kez elle açın**. Elle açılmamış bir uygulama, kutu yeniden başladığında kendiliğinden açılmaz.
4. Ana ekran seçimi sorulursa **Signage Oynatıcı → Her zaman** seçin.
5. Ekranda **6 haneli bir kod** görünür. Panelde **Ekranlar → Ekran ekle** ile bu kodu ve ekranın adını girin, ardından playlist seçin.
6. Ekran dikey duruyorsa ekranın **Ayarlar** penceresinden yönü 90° veya 270° yapın.

APK'yı başka bir sunucu adresiyle derlediyseniz: ekrana 3 saniye içinde 5 kez dokunun ya da kumandada OK/Menü tuşuna basın. Açılan ayar penceresinden sunucu adresini değiştirin.

**Uzaktan kontrol ve cihaz yönetimi için** (isteğe bağlı):

1. Kutuda **Geliştirici seçenekleri → Ağ üzerinden hata ayıklama (adb, port 5555)** ayarını açın.
2. Panelde kutunun **Cihaz yönetimi** sayfasını ilk kez açtığınızda kutunun ekranında "Hata ayıklamaya izin verilsin mi?" sorusu çıkar. **Bu bilgisayara her zaman izin ver** kutusunu işaretleyip onaylayın.

### Samsung ticari ekranlar (QB / QM / QH serileri)

**Tarayıcı yöntemi (önerilen, ek bir şey gerektirmez):**

1. Kumandayla **Home → Source** menüsüne girin. **Web Browser** kutucuğunun üzerine gelip ayarlarını açın. Ayar tarayıcının içinde değil, kaynak listesindeki kutucuktadır.
2. **Ana Sayfa → Özel** seçip `http://<sunucu-ip>/player` adresini girin.
3. **Yenileme Aralığı**'nı **Kapalı** yapın.
4. Giriş kaynağını **Web Browser** yapın. Ekranda çıkan kodla panelden eşleştirin.

**Panelden yönetim (MDC):**

1. Ekranın menüsünde **Ağ → MDC / Ağ kontrolü**'nü ve **Ağ bekleme**'yi (network standby) açın. Ağ bekleme kapalıysa kapatılan ekran panelden yeniden açılamaz.
2. Panelde **Cihaz yönetimi → Samsung ekran ekle** ile ekranın IP adresini girin. Model, seri numarası ve yazılım sürümü otomatik okunur.
3. Ekranın hiç kapanmaması gerekiyorsa (lobi, restoran) ekranın sayfasında **Sürekli açık tut**'u açın.

> Samsung Tizen uygulaması yöntemi (URL Launcher + imzalı `.wgt`) her ekranın DUID'sine bağlı bir Samsung Partner sertifikası gerektirir ve bu betiğin kapsamı dışındadır. Ayrıntılar uygulama deposundaki `tizen/README.md` dosyasında.

### Diğer cihazlar

Modern bir tarayıcısı olan her cihaz (mini PC, akıllı TV tarayıcısı, kiosk) `http://<sunucu-ip>/player` adresini tam ekran açarak oynatıcı olarak kullanılabilir.

---

## Güncelleme ve bakım

### Güncelleme

Kurulum komutunu aynı sunucuda **yeniden çalıştırın**. Betik kurulu sistemi algılar ve bir menü açar:

```
   Bu sunucuda kurulu bir Signage bulundu (/srv/signage/app).
   Adres: http://192.168.50.10   Veri: /srv/signage/data

   Ne yapmak istiyorsunuz?
     1) Güncelle — en son kodu indir ve yeniden derle (ayarlar ve veriler korunur)
     2) Ayarları değiştir — panel adı, adres, port, veri dizini, saat dilimi
     3) Android APK derle
     4) Çıkış
```

Güncellemede yeni sürüm önce ayrı bir dizinde derlenir. Derleme başarısız olursa çalışan sürüm etkilenmez. Güncelleme sırasında ekranlar önbellekten oynamaya devam eder ve 10-30 saniye içinde yeniden bağlanır.

Geliştirme bilgisayarından yayın yapılacaksa (kurulumda `signage` kullanıcısı oluşturulduysa), uygulama deposundaki `deploy.sh` da kullanılabilir:

```bash
ssh-copy-id signage@192.168.50.10
./deploy.sh signage@192.168.50.10
```

### Yararlı komutlar

| Komut | Ne yapar |
|---|---|
| `docker ps --filter name=signage` | Konteyner durumunu gösterir (`healthy` olmalı) |
| `docker logs -f --tail 100 signage` | Uygulama kayıtlarını canlı izler |
| `cd /srv/signage/app && docker compose restart` | Uygulamayı yeniden başlatır |
| `docker exec -it signage reset-password <kullanıcı>` | Panel parolasını sıfırlar |
| `signage-backup` | Elle veritabanı yedeği alır |
| `systemctl list-timers signage-backup.timer` | Sonraki otomatik yedeğin zamanını gösterir |

### Yedekler

- Gecelik veritabanı yedekleri: `/srv/signage/data/backups/signage-1.db` … `signage-7.db` (1 = Pazartesi).
- Medya dosyaları `/srv/signage/data/media/` altındadır. Bunları da yedeklemek için sanal makinenin düzenli yedeğini almanız (Proxmox Backup, Veeam vb.) ya da `/srv/signage/data` dizinini başka bir diske kopyalamanız önerilir.
- Bir yedeği geri yüklemek için:
  ```bash
  cd /srv/signage/app && docker compose stop
  cp /srv/signage/data/backups/signage-3.db /srv/signage/data/signage.db
  docker compose start
  ```

---

## Dosyalar nerede?

```
/srv/signage/
├── .env               Sunucu ayarları (panel adı, port, veri dizini, oynatıcı adresi, saat dilimi)
├── installer.conf     Kurulum bilgileri (sunucu adresi, depo, tarih)
├── app/               Uygulama kodu (her güncellemede yeniden oluşturulur)
├── data/              Veritabanı, medya, yedekler (DEĞERLİ)
│   ├── signage.db
│   ├── media/
│   └── backups/
├── apk/               Derlenen Android APK'ları
├── secrets/android/   APK imza anahtarı (DEĞERLİ — sunucu dışına yedekleyin)
├── build.log          Son Docker derlemesinin kaydı
└── apk-build.log      Son APK derlemesinin kaydı

/usr/local/sbin/signage-backup                  Yedek alma komutu
/etc/systemd/system/signage-backup.{service,timer}  Gecelik yedek zamanlayıcısı
```

---

## Sorun giderme

| Belirti | Olası neden ve çözüm |
|---|---|
| `Etkileşimli terminal bulunamadı` | Betik terminal olmadan (ör. bir otomasyon aracından) çalıştırılmış. Komutu SSH ya da konsol oturumunda çalıştırın. |
| `Bu token … deposunu göremiyor` | Token'da depo seçilmemiş ya da **Contents: Read-only** izni verilmemiş. Token'ı [yukarıdaki gibi](#github-erişim-anahtarı) yeniden oluşturun. |
| `Token geçersiz ya da süresi dolmuş` | Yeni bir token oluşturun. |
| `GitHub'a ulaşılamadı` | Sunucunun internet ve DNS ayarlarını kontrol edin: `curl -I https://api.github.com` |
| `Derleme başarısız` | `/srv/signage/build.log` dosyasının sonuna bakın. Çoğunlukla geçici bir ağ sorunudur, betiği yeniden çalıştırmak yeterli olur. |
| Panel açılmıyor | `docker ps` ile konteynerin çalıştığını, `curl http://127.0.0.1/api/health` ile yanıt verdiğini kontrol edin. Sunucuda bir güvenlik duvarı varsa portun açık olduğundan emin olun. |
| Ekran kod göstermiyor / bağlanmıyor | Ekranın ağından `http://<sunucu-ip>/player` adresine erişilebildiğini doğrulayın. Ekranlar ile sunucu farklı VLAN'lardaysa yönlendirme ve güvenlik duvarı kurallarını kontrol edin. |
| Cihaz yönetimi "unauthorized" diyor | Kutunun ekranındaki hata ayıklama iznini onaylayın. Sunucunun adb anahtarı `/srv/signage/data/adb/` içindedir. Bu dizin silinirse onayın yeniden verilmesi gerekir. |
| Samsung ekran panelden açılmıyor | Ekranın menüsünde **Ağ bekleme** kapalıdır. Açın. |
| APK derlenemedi | `/srv/signage/apk-build.log` dosyasına bakın. En az 6 GB boş disk alanı gerekir. |

---

## Kaldırma

```bash
cd /srv/signage/app && docker compose down
systemctl disable --now signage-backup.timer
rm -f /etc/systemd/system/signage-backup.{service,timer} /usr/local/sbin/signage-backup
docker image rm signage:latest signage-android-build 2>/dev/null
# Veriler dahil her şeyi silmek için (GERİ ALINAMAZ):
# rm -rf /srv/signage
```

---

<sub>Kurulum betiği: [`install.sh`](install.sh) · Uygulama deposu: `Rage0007/signage` (özel)</sub>
