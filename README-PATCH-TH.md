# ROV MOD Installer – Source notes

ไฟล์นี้ปรับจาก Source ที่แนบมา (`ModInstaller-Source-Fixed.zip`) โดยคงฟังก์ชันเดิมทั้งหมด
และแก้ระบบเลือก GAME FOLDER ให้ทำงานจริงบน iPhone ที่ติดตั้งผ่าน ESign

## สาเหตุของปัญหา "กด OPEN ใน Files แล้วไม่มีอะไรเกิดขึ้น"

1. **App ID ที่เซ็นแอปไม่ตรงกับ Bundle ID ของแอป**
   ระบบ Files ของ iOS จะส่งโฟลเดอร์กลับมาทาง `documentPicker(_:didPickDocumentsAt:)`
   ก็ต่อเมื่อ `application-identifier` ที่เซ็นแอป (จาก Provisioning Profile) ตรงกับ
   Bundle ID ของแอป หรือเป็นแบบ wildcard (`TEAMID.*`)
   ถ้าเซ็นด้วยใบรับรอง/โปรไฟล์ของ App ID อื่น (เช่น `com.nonghyup.nheconomy.mdm`)
   หน้าต่าง Files ยังเปิดได้ แต่ปุ่ม OPEN จะไม่ส่ง URL กลับมาเลย
   → แอปต้องเซ็นด้วย Apple ID ของผู้ใช้เองใน ESign (Sign with Apple ID) เท่านั้น
   แอปตรวจค่านี้ได้และแสดงคำเตือนในหน้าแรก (การ์ด "การเซ็นแอป") รวมถึงในข้อความ error
2. **SwiftUI `.fileImporter` ใช้ไม่ได้กับแอปที่เซ็นเอง (self-signed)**
   Source ที่แนบมาใช้ `.fileImporter` ซึ่งในแอปที่ติดตั้งแบบ self-signed มักกดเลือกแล้วไม่มีผล
   → เปลี่ยนกลับมาใช้ `UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder], asCopy: false)`
   พร้อม Delegate ที่เก็บ reference ไว้ ไม่ตั้ง `directoryURL` และไม่หน่วงเวลาใน callback
3. **ไม่มีการ์ด/แถวตรวจสอบการเซ็น** → เพิ่มให้เห็นชัดว่าแอปถูกเซ็นด้วย App ID อะไร

## สิ่งที่แก้ในรอบนี้

1. `FolderPicker.swift`
   - `presentFolder(...)`: ใช้ `UIDocumentPickerViewController` + `UTType.folder` + `asCopy: false`
   - รับผลผ่าน `documentPicker(_:didPickDocumentsAt:)` และ `documentPickerWasCancelled`
   - คง coordinator/picker ไว้จนกว่า iOS จะตอบกลับ; ไม่ตั้ง `directoryURL`; ไม่หน่วงเวลาใน callback
   - ถ้าหน้าต่าง Files ปิดไปโดยไม่มี callback (4 วินาที) จะแจ้งสาเหตุและข้อมูลการเซ็นแอป
   - MOD ZIP ยังใช้ `UIDocumentPickerViewController` + `UTType.zip` + `asCopy: true` เหมือนเดิม
2. `SigningInfo.swift`
   - อ่าน `application-identifier` จาก entitlements ใน code signature และจาก `embedded.mobileprovision`
   - เทียบกับ Bundle ID → แสดงคำเตือนเมื่อไม่ตรงหรือไม่พบข้อมูลการเซ็น
   - ไม่ใช้ entitlement ของ macOS (`files.user-selected.read-write`) มาตัดสินสิทธิ์บน iOS
3. `ModInstallerModel.swift`
   - `scanGame(url:)` ทำงานเบื้องหลังภายใน security scope เดียว: ตรวจสิทธิ์อ่าน → หาโครงสร้างเกม → นับไฟล์ → ทดสอบเขียนจริง → สร้าง bookmark → ค่อยหยุด scope
   - `detectGameCandidates(_:)`: หาทุกตำแหน่งที่ใกล้เคียงโครงสร้างเกม (ลึก 8 ชั้น) ตรวจว่าไฟล์ข้างในอ่านได้จริง
   - ถ้าพบหลายตำแหน่ง → แสดงรายการ (`gameCandidates`) ให้ผู้ใช้กดยืนยัน (`confirmGameCandidate(_:)`)
   - เพิ่ม `gameCandidates`, `gameTotalFiles`, `gameConnected`, `gameStructureText`
   - หลังเลือกโฟลเดอร์สำเร็จ: `GAME FOLDER CONNECTED` + `GAME FOUND: <ชื่อโฟลเดอร์>` ทันที
   - สแกนไม่ผ่าน (ไม่พบ / โครงสร้างไม่ครบ / อ่านหรือเขียนไม่ได้) → ล้างสถานะเกมเดิม ไม่คง GAME FOUND ค้าง
   - เพิ่ม `countFiles(root:)` สำหรับ TOTAL GAME FILES
   - การจับคู่ไฟล์ตาม relative path, สำรองก่อนแทนที่, ตรวจผลหลังเขียน, rollback, restore, import ZIP เดิมยังเหมือนเดิม
4. `ContentView.swift`
   - ปุ่ม `SELECT GAME FOLDER` (เปิด Files ทุกครั้ง) + ปุ่ม `SCAN GAME FOLDER` (ใช้ bookmark เดิมถ้าใช้ได้)
   - แถวใหม่: `GAME FOLDER CONNECTED` (แสดงชื่อโฟลเดอร์ เช่น RoV), `GAME STRUCTURE DETECTED`, `TOTAL GAME FILES`
   - รายการยืนยันตำแหน่งเกมเมื่อพบหลายตำแหน่ง
   - PRE-INSTALL CHECK: `GAME FOLDER SELECTED`, `GAME FOLDER READABLE`, `GAME FOLDER WRITABLE`, `MOD ZIP IMPORTED`, `MOD STRUCTURE VALID`, `ALL FILES SCANNED`
   - การ์ด "การเซ็นแอป" แสดงเมื่อ App ID ไม่ตรงกับ Bundle ID
5. `ModInstaller.entitlements` → `<dict/>` (ไม่ใส่ entitlement ของ macOS ในแอป iOS)
6. `.github/workflows/build-ipa.yml` → fake-sign แบบ ad-hoc โดยไม่ใส่ entitlements

## วิธี Build เป็น IPA

- อัตโนมัติ: push ขึ้น `main` แล้ว GitHub Actions (`Build IPA`) จะรัน xcodebuild จาก `ModInstaller.xcodeproj` (scheme `ModInstaller`) แล้วโหลด `ModInstaller.ipa` ได้จาก release `latest`
- บน Mac: เปิด `ModInstaller.xcodeproj` ใน Xcode → เลือก Team ของคุณ → Product > Archive → Distribute App > Development/Ad-Hoc → Export IPA

## วิธีเซ็นและติดตั้งผ่าน ESign

1. เปิด `ModInstaller.ipa` ใน ESign → เลือก Signature
2. เลือก **Sign with Apple ID** แล้วล็อกอินด้วย Apple ID ของคุณเอง (ESign จะสร้าง Certificate + Provisioning Profile ให้ตรงกับ Bundle ID `com.lunyx.modinstaller23086`)
3. **ห้ามเลือกใบรับรองเก่าที่ App ID เป็น `com.nonghyup.nheconomy.mdm`** เพราะ App ID ไม่ตรงกับ Bundle ID ทำให้ปุ่ม OPEN ใน Files ไม่ส่งโฟลเดอร์กลับมา
4. เซ็นและติดตั้ง → เปิดแอป → การ์ด "การเซ็นแอป" ต้องไม่แสดงเตือน
5. กด `SELECT GAME FOLDER` → Browse > On My iPhone > RoV → OPEN → ต้องเห็น `GAME FOLDER CONNECTED` และชื่อ RoV

## สิ่งที่ยังไม่ได้ทดสอบบน iPhone จริง

- รอบนี้ยังไม่ได้ build/test บน iPhone จริง (ไม่มี macOS/Xcode และไม่มีอุปกรณ์ในสภาพแวดล้อมนี้)
- ตรวจสอบได้เฉพาะการ compile ผ่าน GitHub Actions และตรวจโครงสร้าง IPA
- ต้องทดสอบบนเครื่องจริง: การเลือกโฟลเดอร์, bookmark หลังปิด/เปิดแอป, การเขียนไฟล์ลงโฟลเดอร์ RoV, การติดตั้ง MOD และ RESTORE BACKUP
