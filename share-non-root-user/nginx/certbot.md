# ออกและต่ออายุ cert ด้วย certbot (webroot)

การต่ออายุรันเป็น root ผ่าน systemd timer อยู่แล้ว ผู้ใช้จึงไม่ต้องมี sudo สำหรับเรื่องนี้ มีเพียงการออก cert ใหม่ที่ต้องใช้สิทธิ์

## เตรียมเครื่อง (ผู้ดูแล)

ลง `00-default.conf` และสร้าง `/var/www/acme` ตาม [README](README.md) ก่อน

| | Debian / Ubuntu | RHEL / Rocky / Alma |
|---|---|---|
| ติดตั้ง | `sudo apt install certbot` | เปิด EPEL แล้ว `sudo dnf install certbot` |
| timer | `certbot.timer` | `certbot-renew.timer` |

```bash
# ลงทะเบียน ACME account ครั้งเดียว ใช้อีเมลของทีมดูแล
sudo certbot register --agree-tos -m admin@example.com

# เปิด timer ใช้ชื่อให้ตรง distro และต้องมี --now
# ถ้า enable อย่างเดียว timer จะยังไม่ทำงานจนกว่าจะ reboot
sudo systemctl enable --now certbot.timer
systemctl list-timers --all | grep certbot
```

ถ้าติดตั้ง certbot ผ่าน snap timer จะชื่อ `snap.certbot.renew.timer`

## ออก cert ใหม่

1. DNS ของ domain ชี้มาที่เครื่องนี้ และพอร์ต 80 เข้าถึงได้จากอินเทอร์เน็ต
2. ทดสอบว่า challenge ไปถึง webroot

   ```bash
   DOMAIN=app.example.com
   sudo install -d /var/www/acme/.well-known/acme-challenge
   echo ok | sudo tee /var/www/acme/.well-known/acme-challenge/ping >/dev/null
   curl -fsS "http://$DOMAIN/.well-known/acme-challenge/ping"     # ต้องได้ ok
   sudo rm /var/www/acme/.well-known/acme-challenge/ping
   ```

3. ออก cert ด้วย [wrapper](files/certbot-webroot) ผู้ดูแลหรือสมาชิก `nginx-operators` รันได้ ถ้ายังไม่ได้ติดตั้ง ดู[รูปแบบ B](README.md#รูปแบบ-b-กลุ่ม-nginx-operators)

   ```bash
   sudo /usr/local/sbin/certbot-webroot "$DOMAIN"
   ```

4. ผู้ดูแลลง `files/vhost-https.conf` ตาม [README](README.md#รูปแบบ-a-เพิ่มเว็บให้ผู้ใช้) แล้วทดสอบการต่ออายุ

   ```bash
   sudo certbot renew --dry-run
   ```

   `--dry-run` ไม่รัน deploy hook ถ้าจะตรวจ hook ให้ดู `renew_hook` ใน `/etc/letsencrypt/renewal/<domain>.conf`

domain ที่เข้าจากอินเทอร์เน็ตไม่ได้ใช้วิธีนี้ไม่ได้ ให้ใช้ DNS-01 แทน wildcard ก็ต้องใช้ DNS-01 เช่นกัน

## ทำไมต้องมี wrapper

`sudo certbot ...` ตรง ๆ เท่ากับให้ root เพราะ `--pre-hook`, `--post-hook` และ `--deploy-hook` รันคำสั่งใดก็ได้ในนาม root ส่วน wrapper

- รับเฉพาะชื่อ domain ตัวพิมพ์เล็ก ปฏิเสธ option, wildcard และอักขระอื่น
- ล้าง environment และตั้ง `HOME=/root` เพื่อไม่ให้อ่าน `cli.ini` ของผู้เรียก
- กำหนด webroot และ deploy hook ตายตัว
- ไม่ขยายหรือแก้ cert เดิม ถ้าต้องเพิ่ม domain ใน cert เดิม ผู้ดูแลต้องรัน certbot เอง

สมาชิก `nginx-operators` ยังออก cert ของ domain ใดก็ได้ที่ชี้มาเครื่องนี้ และอาจใช้โควตาของ CA จนหมด ให้สิทธิ์เฉพาะคนที่จำเป็น

## ข้อควรระวัง

- `/etc/letsencrypt/live` และ `archive` ต้องอ่านได้เฉพาะ root อย่า chown หรือให้ ACL กับผู้ใช้ เพราะมี private key
- `/var/www/acme` และ wrapper ต้องเป็นของ root คนที่เขียน webroot ได้จะขอ cert ของทุก domain บนเครื่องได้เอง
- ถ้าพอร์ต 443 ใช้ `stream` แยกตาม SNI หรือมี reverse proxy อื่นอยู่ ให้ใช้ webroot ต่อไป อย่าใช้ `--nginx` ซึ่งจะแก้ config ให้เอง

## ตรวจ log

```bash
sudo certbot certificates
sudo journalctl -u certbot.service --since -7d        # RHEL: certbot-renew.service
```
