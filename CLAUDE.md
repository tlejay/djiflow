# 163 DJI Mic — DJIFlow (ปุ่มไมค์ DJI สั่ง Wispr Flow)

Repo สาธารณะ: https://github.com/tlejay/djiflow — **public** ระวังข้อมูลส่วนตัว (ชื่อจริง/อีเมล/ห้องแชท) ห้ามลง repo · commit ด้วยอีเมล noreply `32982770+tlejay@users.noreply.github.com`

## ผลวิจัย (6 ธ.ค. 2569)
- Receiver DJI Mic Mini (USB VID 0x2ca3 / PID 0x4011) เป็นทั้งการ์ดเสียง + HID
- ปุ่ม **Link บน TX** ส่ง Consumer **Volume Up** (page 0x0C usage 0xE9) — ทั้ง 2 TX แยกกันไม่ได้
- กดรัวเร็ว (double-press) ส่งมาแค่ครั้งเดียว → ใช้ "กดครั้งเดียว = สลับเริ่ม/หยุด" เท่านั้น
- Wispr Flow: Fn = PTT, Fn+Space = hands-free (อ่านจาก `~/Library/Application Support/Wispr Flow/config.json`)

## โครงไฟล์
- `src/djiflow.swift` ตัวแอปทั้งหมด · `src/hid-sniff.swift` ดักดู HID event ของอุปกรณ์
- `install.sh` = build → `~/Applications/DJIFlow.app` → เซ็น → LaunchAgent `com.madebytle.djiflow` (รันซ้ำได้ ใช้แทน deploy, จำค่า `DJIFLOW_APP` เดิมไว้) · `uninstall.sh`
- `scripts/make-signing-cert.sh` สร้างใบรับรอง self-signed "DJIFlow Local Signing" (มีแล้วในเครื่อง Tle) → install.sh เซ็นด้วย designated requirement คงที่ → **สิทธิ์ Accessibility ไม่หลุดตอน rebuild** · ห้ามกลับไปใช้ ad-hoc
- env ทั้งหมดดูตาราง Configuration ใน README · log `~/Library/Logs/djiflow.log`

## เครื่อง Tle
- ตั้ง `DJIFLOW_APP=com.hnc.Discord` — Tle เปิด Discord ค้างไว้ที่ห้องแชทเป้าหมายเอง (โปรแกรมไม่ค้นหาห้อง)
- เสียง: เริ่ม = Glass · หยุด = `SentMessage.caf` (Tle เลือกเอง 6 ธ.ค.) · ยังไม่ว่าง = Tink · สิทธิ์หลุด = Basso 2 ครั้ง (14 ธ.ค.)

## บทเรียน
- ห้ามรันจาก session ของ Claude ตรง ๆ — process ตายตอน session รีสตาร์ท → ใช้ LaunchAgent เท่านั้น
- สิทธิ์หลุด: ลบ/ลากใหม่ไม่พอ → `tccutil reset Accessibility com.madebytle.djiflow` → kickstart → Tle เปิดสวิตช์
- สลับแอปต้องใช้ `/usr/bin/open -b` — `NSRunningApplication.activate()` ถูก macOS 14+ เมินจาก process เบื้องหลัง
- สัญญาณ "Wispr เสร็จ" = clipboard เปลี่ยน **หรือ** แถวใหม่ใน `flow.sqlite` ตาราง `History` status `formatted` (พูดยาวแปลงได้ 5+ วิ) · สถานะ idle → recording → finishing: กดระหว่าง finishing ถูกเมิน (เดิมกดซ้ำกลายเป็นเริ่มอัดใหม่ → Return หาย)
- เสียงเริ่มเล่นก่อนสั่ง Wispr (หน่วง 0.35 วิ) กันเสียงติดเข้าไปในข้อความ · งาน focus+คีย์ทำนอก main thread ไม่งั้นเสียงถูกบล็อก
- ภาพ README (`docs/hero.png`) เป็นแผนภาพ HTML render ด้วย kiki-gh-readme `render.mjs` — ถ้า flow/เสียงเปลี่ยนต้อง render ใหม่
