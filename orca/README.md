# Orca Server สำหรับเครื่องที่มีหลายผู้ใช้

[`orca-server.sh`](orca-server.sh) ติดตั้ง Orca แบบ headless ให้แต่ละบัญชีมี server, พอร์ต, ข้อมูล และรหัสจับคู่ของตัวเอง โดยใช้ binary ชุดเดียวกัน

| คู่มือ | ใช้เมื่อ |
|---|---|
| หน้านี้ | ติดตั้ง server ให้ผู้ใช้หลายคน |
| [ใช้งานชุดเดียวกันบนคอมพิวเตอร์และมือถือ](docs/README.md) | เปิดงานผ่าน SSH แล้วต้องการทำต่อบนมือถือ |
| [ติดตั้งด้วย RPM](docs/rpm-install.md) | `orca-server.sh` ใช้บน RHEL / Rocky / Alma ไม่ได้ |
| [Android emulator และมือถือจริง](docs/android-devices.md) | ทดสอบแอปมือถือจาก server |

ทดสอบบน Ubuntu 24.04 x86_64 เท่านั้น บน RHEL / Rocky / Alma ให้ลองกับบัญชีทดสอบก่อน โดยเฉพาะ SELinux กับ binary ใน `/opt`

## เข้าใช้ได้สองทาง

| | SSH target | Orca Server |
|---|---|---|
| เข้าจาก | Orca บนคอมพิวเตอร์ | Orca Mobile หรือ Add server บนคอมพิวเตอร์ |
| ใครติดตั้งและเปิด | Orca บนคอมพิวเตอร์ ทำเองเมื่อต่อ SSH | ผู้ดูแลรัน `orca-server setup` |
| ฟังที่ | `127.0.0.1` | IP ของ VPN |
| ข้อมูล | `~/.orca` | `~/.config/orca` |
| หลัง reboot | ต้องต่อ SSH อีกครั้ง | ขึ้นเอง |

สองทางนี้เป็น runtime แยกกัน งานที่เปิดทางหนึ่งจะไม่เห็นในอีกทาง ใช้คู่กันได้ตราบที่ข้อมูลอยู่คนละโฟลเดอร์ **อย่าตั้งให้ทั้งสองใช้ data root เดียวกัน** เพราะจะแย่ง lock และเปิดได้แค่ตัวเดียว ถ้าต้องการเห็นงานชุดเดียวกัน ให้ใช้ [proxy สำหรับมือถือ](docs/README.md)

ถ้าใช้แค่ SSH target ไม่ต้องลง Orca Server เลย ไปที่ **Settings → SSH → Add Target** แล้วใส่ `USER@SERVER` โดยแต่ละคนต้องใช้บัญชี Linux ของตัวเอง ไม่เช่นนั้นงานจะไปอยู่ใน home ของคนอื่น

## ติดตั้ง (ผู้ดูแล)

ต้องมี `bash`, `curl`, `tar`, `python3`, `systemd`, `runuser`, `ss` และ `ip`

```bash
sudo ./orca-server.sh setup alice                      # ครั้งแรกจะดาวน์โหลด binary ลง /opt
sudo orca-server setup bob                             # ครั้งต่อไปเรียกจาก /usr/local/bin ได้
sudo orca-server setup carol --interface wg0 --port 6810
sudo orca-server list
```

- **ถ้าขึ้น `command not found`** `secure_path` ของ sudo บางเครื่องไม่มี `/usr/local/bin` ให้ใช้ `sudo /usr/local/bin/orca-server`
- **ที่อยู่** ถ้าเครื่องมี WireGuard interface เดียว จะใช้ IP ของ interface นั้น ถ้ามีหลายตัวต้องระบุ `--interface` ถ้าไม่มีเลยจะใช้ IP ของ default route ซึ่งอาจเป็นวง LAN ให้ดูบรรทัด `bind` ที่สคริปต์พิมพ์ออกมาทุกครั้ง
- **พอร์ต** ค่าเริ่มต้นคือ `6800 + UID − 999` เช่น UID 1000 ได้ 6801 พอร์ตใช้ร่วมกันทั้งเครื่อง จึงห้ามซ้ำ รวมถึงพอร์ตของ [proxy มือถือ](docs/README.md) ถ้าค่าเริ่มต้นชนกันให้ใช้ `--port`
- **binary** อยู่ที่ `/opt/orca-server/<version>` เป็นของ root และตรวจ sha256 ก่อนติดตั้ง
- **linger** สคริปต์เปิดให้ เพื่อให้ service ทำงานโดยไม่ต้อง login

ไม่ควรใช้ `--bind 0.0.0.0` เพราะจะเปิดทุก interface รวมถึงวงที่ไม่ได้ตั้งใจ

### Firewall

สคริปต์ไม่แก้ firewall ให้ เปิดเฉพาะพอร์ตของแต่ละคนและเฉพาะจากวง VPN ตัวอย่างใช้วง `10.0.0.0/24`

```bash
# ufw
sudo ufw allow in on wg0 to any port 6801 proto tcp

# firewalld
sudo firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="10.0.0.0/24" port port="6801" protocol="tcp" accept'
sudo firewall-cmd --reload
```

ตรวจด้วยว่า firewall เปิดทำงานจริง (`sudo ufw status` หรือ `sudo firewall-cmd --state`) ถ้าปิดอยู่ ทุกคนที่ route มาถึง IP นั้นจะต่อพอร์ตได้ และเหลือแค่รหัสจับคู่เป็นด่านเดียว

### อัปเดตและถอน

```bash
sudo orca-server update --version VERSION    # ดึง sha256 จาก GitHub แล้วรีสตาร์ททุกบัญชี
sudo orca-server remove alice                # เก็บข้อมูลไว้
sudo orca-server remove alice --purge        # ลบ ~/.config/orca ด้วย
```

## จับคู่อุปกรณ์ (ผู้ใช้)

เจ้าของบัญชีรันเอง ไม่ต้องใช้ sudo และต่อ VPN บนอุปกรณ์ก่อน

| อุปกรณ์ | คำสั่ง | นำไปใช้ที่ |
|---|---|---|
| มือถือ | `orca-server pair --mobile` | สแกน QR ใน Orca Mobile → Pair |
| คอมพิวเตอร์ | `orca-server pair` | วาง link `orca://pair?...` ที่ Add server |

- รหัสหนึ่งชุดใช้ได้กับอุปกรณ์เดียวครั้งเดียว และรหัสของมือถือกับคอมพิวเตอร์ใช้แทนกันไม่ได้
- QR และ link ใช้แทนรหัสผ่านได้ ห้ามส่งต่อหรือใส่ใน log
- ถ้าหน้า Add server แนะนำให้รัน `orca serve` ให้ข้ามไป เพราะ service รันอยู่แล้ว

```bash
orca-server devices
orca-server revoke DEVICE_ID
orca-server status
orca-server restart
orca-server logs
```

ผู้ดูแลออกรหัสแทนได้ด้วย `sudo orca-server pair alice --mobile`

## แก้ปัญหา

| อาการ | ตรวจ |
|---|---|
| `port ... is used by` | เลือกพอร์ตอื่นด้วย `--port` |
| service active แต่ต่อไม่ได้ | `ss -ltn`, firewall และ VPN ลองเปิด `http://IP:PORT/` จากอุปกรณ์นั้น การ ping จาก server ไปหาอุปกรณ์ไม่ได้พิสูจน์ทิศทางนี้ |
| จับคู่แล้วไม่เห็นงานที่เปิดผ่าน SSH | เป็นคนละ runtime ดู [คู่มือใช้งานร่วมกับมือถือ](docs/README.md) |
| มือถือที่ใช้งานผ่าน SSH runtime เข้าไม่ได้หลัง Orca อัปเดต | พอร์ต loopback ของแต่ละบัญชีอาจสลับกัน ดู [ทำไมต้องแยก M กับ P](docs/README.md#ทำไมต้องแยก-m-กับ-p) |
| `runtime_unavailable` | CLI ใช้ `ORCA_USER_DATA_PATH` คนละที่กับ server ให้เรียกผ่าน `orca-server` |
| exit code 3 | มี Orca อีกตัวถือ lock ของ data root เดียวกัน |

## ความปลอดภัย

- อุปกรณ์ที่จับคู่แล้วเข้าถึง terminal และไฟล์ของบัญชีนั้นได้ ถ้าบัญชีมี sudo แบบไม่ถามรหัส อุปกรณ์นั้นก็เท่ากับ root
- ข้อมูลแยกตาม home และ UID แต่ผู้ดูแลที่มี sudo ยังอ่านได้ทั้งหมด
- ถอนอุปกรณ์ที่หายหรือเลิกใช้ด้วย `orca-server revoke` ทันที
