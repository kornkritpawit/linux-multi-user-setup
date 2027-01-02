# คู่มือตั้งเครื่อง Linux ให้หลายคนใช้ร่วมกัน

คู่มือและไฟล์ตั้งค่าสำหรับ server ที่มีผู้ใช้หลายคน แต่ละคนใช้บัญชีของตัวเองและทำงานร่วมกันได้ โดยไม่ต้องแจกสิทธิ์ root

ทุกอย่างทำผ่าน command line บน server ที่เข้าทาง SSH ไม่ต้องมี desktop หรือหน้าจอ

## เริ่มจากตรงไหน

| ลำดับ | คู่มือ | ได้อะไร |
|---|---|---|
| 1 | [เพิ่มผู้ใช้](share-non-root-user/README.md) | บัญชี, SSH key, `/workspace` และ Claude Code |
| 2 | [nginx และ cert](share-non-root-user/nginx/README.md) | เปิดเว็บของผู้ใช้ผ่าน nginx กลาง |
| 3 | [Docker ร่วมกัน](share-non-root-user/docker/docker-share-workspace.md) | rootless daemon กลางแทนกลุ่ม `docker` |
| 4 | [จำกัดพื้นที่ดิสก์](share-non-root-user/storage-quota.md) | เพดานพื้นที่รายคน กันดิสก์เต็มทั้งเครื่อง ถ้าใช้ VM ดู [KVM / Proxmox](share-non-root-user/storage-vm.md) |
| 5 | [เครื่องมือนักพัฒนา](dev-tool/README.md) | AI CLI, Node.js, Python, .NET, Rust, Android, gh และ glab ใน home ของแต่ละคน |
| เลือกใช้ | [แบ่งกลุ่มราย path](share-non-root-user/path-access.md) | กำหนดว่าใครเข้าโฟลเดอร์ไหนได้ และเพดานของแต่ละโฟลเดอร์ |
| เลือกใช้ | [หน้าตา terminal](terminal-setup/README.md) | prompt แบบ Oh My Posh และเดาคำสั่งจาก history |
| เลือกใช้ | [Herdr session กลาง](herdr/herdr-share-session.md) | หลายคนใช้ terminal session เดียวกัน |
| เลือกใช้ | [Orca Server](orca/README.md) | Orca แยกรายคน และใช้ต่อบนมือถือ |
| เลือกใช้ | [DeepSeek Harness](dsh/deepseek-harness-setup.md) | ใช้ `dsh` ใน Orca ผ่าน LLM gateway |

ก่อนให้สิทธิ์ใคร อ่าน [สิทธิ์ที่เท่ากับ root](share-non-root-user/README.md#สิทธิ์ที่เท่ากับ-root)

## พื้นฐานที่ควรรู้ก่อน

ถ้ายังไม่คุ้นกับ Linux, SSH key, Git หรือ Cloudflare Tunnel อ่าน [linux-tutorials](https://github.com/utarn/linux-tutorials/tree/main/manual) ก่อน คู่มือชุดนั้นเขียนสำหรับเครื่องที่ใช้คนเดียว บน server ที่ใช้ร่วมกันอย่าทำตามสองเรื่องนี้

- เพิ่มผู้ใช้เข้ากลุ่ม `docker` ให้ใช้ [Docker ร่วมกันแบบ rootless](share-non-root-user/docker/docker-share-workspace.md) แทน
- ตั้ง sudo แบบไม่ถามรหัสผ่าน หรือเปิด AI agent แบบข้ามการขออนุญาตในบัญชีที่มี sudo

## ค่าตัวอย่าง

ต้องแทนค่าเหล่านี้ด้วยของเครื่องตัวเองก่อนรัน

| ในคู่มือ | หมายถึง |
|---|---|
| `alice`, `bob`, `carol` | ผู้ใช้ทั่วไป |
| `10.0.0.10`, `10.0.0.0/24`, `wg0` | IP, วง และ interface ของ VPN |
| `example.com` | domain |
| `tank/home`, `tank/workspace` | ZFS dataset ของ `/home` และ `/workspace` |
| `/dev/vg0/data`, `/data` | partition และจุด mount |
| `alice-vm`, `101`, `vmdata` | ชื่อ VM, VMID และที่เก็บดิสก์ VM |
| `@DOMAIN@`, `@PORT@`, `@VPN_IP@` | ค่าใน template ที่คู่มือแทนให้ด้วย `sed` |
| `dockerdev`, `herdrshare` | บัญชีกลางของ service ถ้าเปลี่ยนชื่อต้องแก้ในไฟล์ที่เกี่ยวข้องด้วย |

## ก่อนใช้งาน

- คำสั่งครอบคลุม Debian / Ubuntu และ RHEL / Rocky / Alma ที่ใช้ systemd ลองบนเครื่องทดสอบก่อนเครื่องจริง
- เปิด session ของผู้ดูแลค้างไว้อีกหน้าต่างระหว่างแก้ sudo, SSH หรือ firewall
- แต่ละคู่มือมีหัวข้อตรวจผล ให้ทดสอบด้วยบัญชีผู้ใช้จริงทุกครั้ง
- อย่า commit รหัสผ่าน, token, private key, QR หรือ pairing link ลง repo นี้
