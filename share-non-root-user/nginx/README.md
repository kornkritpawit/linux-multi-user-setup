# nginx สำหรับเครื่องที่มีหลายผู้ใช้

ให้ผู้ใช้ทั่วไปเปิดเว็บของตัวเองผ่าน nginx กลาง โดยไม่ต้องให้สิทธิ์ root

> **ใครแก้ config ของ nginx ได้ และทำให้ nginx โหลด config นั้นได้ คนนั้นเท่ากับ root**
> จะแก้ผ่าน ACL, group หรือ sudoers ก็ได้ผลเหมือนกัน การจำกัด sudo เหลือแค่ `nginx -t` กับ `reload` ไม่ช่วย

nginx master รันเป็น root และเปิดไฟล์ตามที่ config สั่ง

| ผู้ใช้เขียนได้ | ใช้ยกระดับสิทธิ์อย่างไร |
|---|---|
| `nginx.conf` | `load_module` โหลดโค้ดของผู้ใช้เข้า process ที่เป็น root แค่ `sudo nginx -t` ก็โหลดแล้ว |
| `conf.d/` หรือ `sites-*/` อย่างเดียว | `log_format` + `access_log` เขียนข้อความที่กำหนดเองลงไฟล์ใดก็ได้ในนาม root เช่นไฟล์ใน `/etc/cron.d/` |

SELinux แบบ enforcing ลดผลกระทบได้บางส่วน แต่อย่าใช้เป็นเหตุผลในการเปิดสิทธิ์นี้

## เลือกรูปแบบ

| รูปแบบ | ผู้ใช้ทำได้ | เหมาะกับ |
|---|---|---|
| **A. ผู้ดูแลลง vhost ให้** (แนะนำ) | รันและแก้แอปหลังพอร์ตของตัวเอง ไม่ต้องมี sudo | ผู้ใช้ทั่วไป |
| **B. A + กลุ่ม `nginx-operators`** | เพิ่มการตรวจ config, reload และออก cert ผ่าน wrapper แต่แก้ config ไม่ได้ | คนช่วยดูแลที่ไม่ควรได้ root |
| **C. ให้แก้ config เอง** | ทุกอย่างบนเครื่อง | ผู้ดูแลเครื่องเท่านั้น ให้ sudo เต็มไปตรง ๆ จะชัดเจนกว่า |

```text
Internet/VPN → nginx (root ดูแล config) → 127.0.0.1:PORT → แอปของผู้ใช้
```

## ความต่างของแต่ละ distro

| รายการ | Debian / Ubuntu | RHEL / Rocky / Alma |
|---|---|---|
| ติดตั้ง | `sudo apt install nginx` | `sudo dnf install nginx` |
| vhost ที่ใช้ในคู่มือนี้ | `/etc/nginx/conf.d/*.conf` | `/etc/nginx/conf.d/*.conf` |
| บัญชีของ worker | `www-data` | `nginx` |
| default site ที่ติดมา | ลบ `/etc/nginx/sites-enabled/default` | server block ใน `nginx.conf` ปล่อยไว้ได้ |
| SELinux | ปกติไม่ใช้ | ต้องเปิด `httpd_can_network_connect` |
| firewall | `ufw` (ถ้าเปิด) | `firewalld` |

## ติดตั้งครั้งแรก (ผู้ดูแล)

รันจากโฟลเดอร์นี้

```bash
# Debian/Ubuntu: เอา default site ออกก่อน ไม่งั้น default_server จะซ้ำกัน
sudo rm -f /etc/nginx/sites-enabled/default

sudo install -d -m 755 /var/www/acme
sudo install -m 644 files/00-default.conf /etc/nginx/conf.d/00-default.conf
sudo nginx -t && sudo systemctl enable --now nginx && sudo systemctl reload nginx
```

ถ้าเครื่องมี `default_server` ที่พอร์ต 80 อยู่แล้ว เช่นส่งต่อไป reverse proxy ตัวอื่น ให้ย้ายเฉพาะ `map` และ `location` ของ ACME ไปใส่ในของเดิมแทน

เฉพาะ RHEL / Rocky / Alma

```bash
sudo restorecon -Rv /var/www/acme /etc/nginx
sudo setsebool -P httpd_can_network_connect 1     # ไม่เปิดจะได้ 502 ตอน proxy
sudo firewall-cmd --permanent --add-service=http --add-service=https
sudo firewall-cmd --reload
```

## รูปแบบ A: เพิ่มเว็บให้ผู้ใช้

1. ผู้ดูแลจองพอร์ตให้ผู้ใช้ และจดไว้ว่าพอร์ตไหนเป็นของใคร ผู้ใช้รันแอปโดย bind ที่ `127.0.0.1:PORT`
2. ผู้ดูแลลง vhost จาก template

   ```bash
   DOMAIN=app.example.com
   PORT=8080
   sed -e "s/@DOMAIN@/$DOMAIN/g" -e "s/@PORT@/$PORT/g" files/vhost-http.conf |
     sudo tee "/etc/nginx/conf.d/$DOMAIN.conf" >/dev/null
   sudo nginx -t && sudo systemctl reload nginx
   ```

   ถ้า `nginx -t` ไม่ผ่าน ให้แก้หรือลบไฟล์นั้นทันที ไฟล์ที่ผิดจะทำให้ nginx เปิดไม่ขึ้นหลัง reboot
3. ถ้าต้องการ HTTPS ให้ข้ามข้อ 2 ไปออก cert ก่อนตาม [certbot.md](certbot.md) แล้วลง `files/vhost-https.conf` ด้วยคำสั่งเดียวกัน

หลังจากนี้ผู้ใช้ deploy แอปเองได้ตลอดโดยไม่ต้อง reload nginx

พอร์ตบน `127.0.0.1` ใช้ร่วมกันทั้งเครื่อง ผู้ใช้คนอื่นเปิดเข้าแอปตรงได้โดยไม่ผ่าน nginx และจองพอร์ตเดียวกันได้ตอนที่แอปปิดอยู่ แอปจึงต้องตรวจ login เอง

## รูปแบบ B: กลุ่ม nginx-operators

```bash
sudo groupadd -f nginx-operators
sudo usermod -aG nginx-operators alice

sudo install -o root -g root -m 755 files/certbot-webroot /usr/local/sbin/certbot-webroot
sudo visudo -cf files/nginx-operators &&
  sudo install -o root -g root -m 440 files/nginx-operators /etc/sudoers.d/nginx-operators
```

- ตรวจด้วย `visudo -cf` **ก่อน** วางไฟล์ เพราะไฟล์ที่ผิดใน `/etc/sudoers.d/` อาจทำให้ใช้ sudo ไม่ได้
- ไฟล์ใน `/etc/sudoers.d/` ที่ชื่อมีจุด เช่น `alice.conf` จะถูกข้ามโดยไม่แจ้ง
- ใช้ path เต็มและไม่ใช้ wildcard
- ไม่ให้ `restart` เพราะถ้า config ผิดเว็บจะดับทั้งเครื่อง ส่วน `reload` จะใช้ config เดิมต่อ

สมาชิกกลุ่มใช้ได้หลัง login ใหม่

```bash
sudo nginx -t
sudo systemctl reload nginx
sudo /usr/local/sbin/certbot-webroot app.example.com
sudo /usr/local/sbin/certbot-webroot --list
```

## ตรวจสิทธิ์หลังตั้งค่า

แทน `alice` ด้วยผู้ใช้จริง

```bash
# ต้องไม่มีบรรทัดใดออกมา (ใช้ทั้ง mode, group และ ACL จริงในการตรวจ)
sudo -u alice find -L /etc/nginx /usr/local/sbin/certbot-webroot -writable 2>/dev/null

sudo -l -U alice                                  # มีเฉพาะที่ตั้งใจให้
id -nG alice                                      # ไม่มี sudo, wheel, docker, lxd
```

| คำสั่งที่รันเป็น alice | ผลที่ต้องได้ |
|---|---|
| `sudo -n nginx -t` | A ถูกปฏิเสธ, B ผ่าน |
| `sudo -n systemctl restart nginx` | ถูกปฏิเสธ |
| `sudo -n certbot renew` | ถูกปฏิเสธ |
| `sudo -n /usr/local/sbin/certbot-webroot --deploy-hook=id a.example.com` | B ขึ้น `invalid domain` |

## ถ้าเคยให้ ACL ไว้แล้ว

ถอน ACL และเปลี่ยนเจ้าของไฟล์ที่ผู้ใช้สร้างไว้ ถ้าถอนแค่ ACL ผู้ใช้จะยังแก้ไฟล์ที่ตัวเองเป็นเจ้าของได้

```bash
sudo getfacl -R -p /etc/nginx | sudo tee /root/nginx-acl.backup >/dev/null
sudo setfacl -R -x u:alice,d:u:alice /etc/nginx
sudo find /etc/nginx -user alice -exec chown -h root:root {} +
```

จากนั้นรันคำสั่งตรวจด้านบน และอ่าน config ที่ผู้ใช้เคยแก้ให้ครบ **ก่อน** รัน `nginx -t`, `nginx -T` หรือ reload ครั้งถัดไป เพราะทั้งสามคำสั่งโหลด config นั้นในนาม root

หากต้องการย้อนกลับ ใช้ `sudo setfacl --restore=/root/nginx-acl.backup`

## แก้ปัญหา

| อาการ | ตรวจ |
|---|---|
| 502 | แอปฟังที่พอร์ตนั้นหรือไม่ (`ss -ltn`) บน RHEL ตรวจ `getsebool httpd_can_network_connect` |
| ได้ 404 จาก default server | `server_name` ไม่ตรง หรือยังไม่ได้ reload |
| `duplicate default server` | มี `default_server` อยู่แล้ว ค้นด้วย `sudo nginx -T \| grep default_server` |
| `unknown "connection_upgrade" variable` | ยังไม่ได้ลง `00-default.conf` |
| WebSocket หลุดเมื่อเงียบเกิน 60 วินาที | เพิ่ม `proxy_read_timeout` ใน `location /` |
