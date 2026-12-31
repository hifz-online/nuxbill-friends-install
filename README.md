# Friends — PHPNuxBill (حزمة تركيب على سيرفر محلي)

بانل NuxBill بنسخة Friends: عربي RTL، عملة ج.م، مصلحات جاهزة، ثيم، قالب كارت طباعة، وباتشات اللغة والقوائم والشارتات.

الحزمة **من غير أي داتا عملاء**: بتركّب البانل فاضي بسكيما كاملة + 21 باقة + 9 بروفايلات سرعة + حساب أدمن.

## المحتويات

| المجلد | إيه هو |
|---|---|
| `deploy/` | Dockerfile وكل ملفات البناء (الثيم، الباتشات، قالب الكارت والخلفيات، سكربتات التشغيل، الباكب اليومي) |
| `schema/schema.sql.gz` | سكيما الداتابيز + الإعدادات + الباقات + حساب الأدمن (مفيش عملاء ولا كروت) |
| `docker-compose.yml` | بانل + MySQL 8 في كونتينرز منفصلة |
| `install.sh` | اللي بيركّب كل حاجة |

## قبل ما تبدأ

- Docker و docker-compose موجودين
- بورت **8090** للبانل و**3307** للداتابيز فاضيين (السيرفر عليه sas-go على 8080/8081/8880 وMySQL 5.7 على 3306 — الحزمة مش بتلمسهم) (السكربت بيتأكد بنفسه)
- إنترنت على السيرفر (البناء بينزّل صورة PHP والحزم)

**مهم:** الحزمة مش بتلمس أي MySQL أو خدمة شغالة على السيرفر. الداتابيز الجديدة على `127.0.0.1:3307` وعلى loopback بس، بفوليوم منفصل في `/opt/nuxbill/data/db`.

## التركيب

```bash
git clone https://github.com/hifz-online/nuxbill-friends-install.git /tmp/nuxbill-friends
cd /tmp/nuxbill-friends
sudo bash install.sh
```

السكربت: ينسخ على `/opt/nuxbill` ← يعمل `.env` بباسورد داتابيز عشوائي ← يبني الصورة ← يشغّل الكونتينرز ← يستورد السكيما أول مرة ← يطبع اللينك.

## بعد التركيب

- البانل: `http://<ip-السيرفر>:8090/admin` — يوزر `admin` / باسورد `admin` (**غيّرهم فورًا**)
- الباكب اليومي: `/opt/nuxbill/data/backups` — كل يوم 02:30، آخر 7 نسخ

## أوامر مفيدة

```bash
cd /opt/nuxbill
docker-compose ps
docker-compose logs -f panel
docker-compose restart panel
docker-compose down            # إيقاف (الداتا محفوظة في ./data)
```

## تحديث الحزمة (ثيم أو أي ملف)

أمرين، والداتابيز والباكب مش بيتأثروا:

```bash
cd /tmp/nuxbill-friends && sudo git pull
sudo bash /tmp/nuxbill-friends/install.sh
```

السكربت بيعرف إن البانل متسطّب قبل كده (البورتات ماسكها كونتينرات `nuxbill-*`)، بيحتفظ بـ`.env` وبباسورد الداتابيز، بيعيد بناء الصورة ويعيد تشغيل الكونتينرات. لو عايز الثيم بس من غير سكربت:

```bash
cd /opt/nuxbill
docker-compose build panel && docker-compose up -d panel
```

## استرجاع نسخة

```bash
cd /opt/nuxbill
gunzip -c data/backups/nuxbill-YYYYMMDD-HHMMSS.sql.gz | \
  docker exec -i nuxbill-db mysql -uroot -p"$(grep DB_PASS .env | cut -d= -f2)" nuxbill
```

## الربط بالراوتر

البانل على نفس شبكة الراوترات: حط IP الراوتر في **الشبكة ← الراوترات** (API على 8728) ويشتغل على طول، مفيش حاجة لـVPN ولا IP عام.
