# Android emulator และมือถือจริงบน server

## มือถือจริงผ่าน Wireless debugging

มือถือกับ server ต้อง route ถึงกัน เช่นอยู่ใน VPN เดียวกัน mDNS มักไม่ข้าม VPN จึงต้องใส่ IP และพอร์ตเอง

บนมือถือ เปิด Developer options → **Wireless debugging** → **Pair device with pairing code** จะได้ IP, พอร์ตสำหรับ pair และรหัส 6 หลัก ส่วนพอร์ตสำหรับ connect อยู่ที่หน้าหลักของ Wireless debugging และเป็นคนละเลขกัน

```bash
adb pair PHONE_IP:PAIR_PORT          # ใส่รหัส 6 หลักเมื่อถาม
adb connect PHONE_IP:CONNECT_PORT
adb devices -l
adb exec-out screencap -p > screen.png
```

- พอร์ตเปลี่ยนได้ทุกครั้งที่เปิด Wireless debugging ให้อ่านจากหน้าจอใหม่
- adb server ใช้พอร์ต 5037 ร่วมกันทั้งเครื่อง ผู้ใช้คนอื่นบนเครื่องเดียวกันจึงสั่งมือถือที่ต่ออยู่ได้ ถ้าใช้พร้อมกันหลายคน ให้ตั้ง `ANDROID_ADB_SERVER_PORT` คนละเลข และ `adb disconnect` เมื่อเลิกใช้
- ปิด Wireless debugging บนมือถือเมื่อใช้เสร็จ

## Emulator

server ที่เป็น VM ต้องเปิด nested virtualization และผู้ใช้ต้องเข้าถึง `/dev/kvm` ได้

```bash
systemd-detect-virt
ls -l /dev/kvm
~/Android/Sdk/emulator/emulator -accel-check
```

สั่งผ่าน Orca ภาพจะแสดงใน Orca บนคอมพิวเตอร์ที่ต่อเข้ามา

```bash
orca emulator devices --worktree active
orca emulator attach DEVICE --worktree active
orca emulator exec --command "tap 0.5 0.7" --worktree active
```

ถ้า emulator crash ตอนบูต ดูสาเหตุด้วย `coredumpctl list` แล้วลอง `hw.gpu.mode = off` ใน `~/.android/avd/NAME.avd/config.ini` วิธีนี้ยังไม่ยืนยันว่าแก้ได้ทุกเครื่อง

## iOS

iOS Simulator และการ debug ผ่าน Xcode ต้องใช้ macOS จึงรันบน server Linux ไม่ได้
