# Nexus Service Marketing System — Flutter Mobile App

Ứng dụng di động đồng hành của hệ thống viễn thông **Nexus Service Marketing System** (*eProject Semester 3 — FPT Aptech*), xây dựng bằng **Flutter `3.47.4` / Dart `3.13.3`** theo phong cách **Apple Light Bento + Liquid Glass** (Light Mode, 100% English UI, Android package `com.nexus.service`).

Ứng dụng kết nối trực tiếp tới backend **.NET 10** (`eproject-sem3-nexus-service`) qua phiên **Cookie (`Nexus.Session`) + `X-CSRF-Token`**, hỗ trợ đầy đủ **quy trình cung cấp dịch vụ 8 bước (Tech-Lead)**, tải ảnh/PDF chứng từ hiện trường, quản lý cước/tiền cọc và nhận thông báo đẩy **Firebase Cloud Messaging (FCM)**.

---

## 1. Yêu cầu môi trường

- **Flutter SDK** `>= 3.47.x` (Dart `^3.13.3`)
- **Android Studio** kèm:
  - **JDK 17**
  - **Android SDK Platform 37** (`compileSdk = 37`, `minSdk >= 24`)
  - Máy ảo Android (AVD) có **Google Play / Google APIs** (để nhận Push Notification FCM) hoặc điện thoại Android thật bật *USB Debugging*
- **Backend đồng hành** (`eproject-sem3-nexus-service`) chạy ở cổng `5168` (dùng **Docker Desktop** hoặc **.NET 10 SDK**)

---

## 2. Hướng dẫn chạy dự án (Quick Start)

### Bước 1 — Khởi chạy Backend `.NET 10` (cổng `5168`)

Trong thư mục repo backend (`eproject-sem3-nexus-service`), chọn **1 trong 2 cách**:

- **Cách A — Chạy Docker SQL Server + API (khuyên dùng):**
  ```powershell
  docker compose up -d --build
  ```
  *(Đảm bảo trong `.env` bật `NEXUS_SEED_DEMO=true` và `NEXUS_ALLOW_HTTP_COOKIES=true` để có sẵn dữ liệu demo và cookie HTTP cục bộ.)*

- **Cách B — Chạy nhanh chế độ SQLite `--demo` (không cần Docker):**
  ```powershell
  dotnet run --project backend/Nexus.Api -- --demo
  ```

Kiểm tra backend đã lên: mở `http://127.0.0.1:5168/healthz` (hoặc `/api/public/plans`) thấy trả HTTP `200`.

---

### Bước 2 — Cài dependencies Flutter

```powershell
cd d:\fptaptech\project\app-nexus-service
flutter pub get
```

---

### Bước 3 — Mở đường nối mạng tới Backend (`127.0.0.1:5168`)

Mặc định app trỏ về `http://127.0.0.1:5168` (`kDefaultApiBaseUrl` trong `lib/core/network/nexus_api_client.dart`).

- **Với Android Emulator hoặc điện thoại thật cắm cáp USB:** chạy lệnh sau sau khi máy ảo/điện thoại đã online:
  ```powershell
  adb reverse tcp:5168 tcp:5168
  ```
  *(Lưu ý: cần chạy lại lệnh này mỗi khi Cold Boot máy ảo hoặc rút/cắm lại cáp USB.)*

- **Hoặc nếu chạy qua mạng Wi-Fi LAN (không dùng `adb reverse`):** truyền IP máy chủ backend bằng `--dart-define`:
  ```powershell
  flutter run --dart-define=API_BASE_URL=http://<LAN_IP_CUA_MAY_TINH>:5168
  ```

---

### Bước 4 — Chạy ứng dụng

- **Chạy bằng Android Studio (khuyên dùng):**
  1. Mở thư mục `app-nexus-service` trong Android Studio.
  2. Chọn thiết bị/máy ảo Android ở thanh công cụ trên cùng.
  3. Bấm **Run (`Shift + F10`)**.

- **Hoặc chạy bằng dòng lệnh:**
  ```powershell
  flutter run
  ```

---

### Thanh toán PayPal Sandbox trên Android

- Cấu hình PayPal Sandbox ở API. Sau khi cập nhật ứng dụng, chạy `flutter pub get` và **Stop → Run** trong Android Studio để nạp plugin mở trình duyệt và khai báo Android mới.
- Đăng nhập Customer, chọn **Bills → Pay with PayPal → Continue to PayPal**. Dùng tài khoản người mua Sandbox để xác nhận toàn bộ dư nợ.
- Chọn **Return to Nexus** trong trình duyệt. Nếu điện thoại vẫn ở trình duyệt, chuyển lại Nexus thủ công và chọn **Check payment** khi đã duyệt. Chỉ coi giao dịch hoàn tất khi thấy biên nhận hoặc lịch sử thanh toán đã cập nhật.
- Nếu mạng gián đoạn, mở lại hóa đơn và chọn **Retry Confirmation**. App dùng lại mã đơn đã lưu. Nếu API trả `503` khi tạo đơn, hóa đơn vẫn chưa thanh toán.
- App gửi `Origin` dạng `http://127.0.0.1:<cổng tạm>` khi tạo đơn. API dùng địa chỉ này để chuyển trình duyệt về điện thoại. Cổng tạm chỉ lắng nghe trên điện thoại trong lúc checkout. Chỉ cần chuyển tiếp cổng API khi chạy qua USB.

## 3. Tài khoản Demo (Đăng nhập 1 chạm)

Trong màn hình **Sign In** (bấm biểu tượng tài khoản góc trên phải ở màn Home), app tích hợp sẵn **6 chip đăng nhập nhanh** (mật khẩu chung: `Nexus-Demo-2026!`):

| Vai trò | Username | Chức năng chính trên Mobile |
| :--- | :--- | :--- |
| **Customer** | `customer.demo` | Tổng quan kết nối, theo dõi đơn dịch vụ 8 bước, đánh giá sao, xem & thanh toán hóa đơn |
| **Retail** | `retail.demo` | Quản lý/sửa khách hàng, tạo & xác nhận đơn hàng tại quầy 1 chạm (`Create Order` — vai trò duy nhất tạo đơn), nộp cọc đợt 1 & phụ phí đợt 2, thu cước tại quầy |
| **Technical** | `technical.demo` | Khảo sát hiện trường (chụp ảnh chứng từ, vật tư phát sinh), lắp đặt & nghiệm thu, quản lý vòng đời đường dây (Suspend / Reactivate / Terminate / Overdue) |
| **Tech-Lead** | `techlead.demo` | Duyệt khảo sát & chốt giá vật tư (+12.24% thuế), duyệt nghiệm thu & kích hoạt mã tài khoản 16 ký tự (hoặc yêu cầu Rework), quản lý đường dây |
| **Billing** | `billing.demo` | Xác nhận/từ chối cọc đợt 1 & phụ phí đợt 2, xuất hóa đơn theo kỳ (`Generate Bill`), thu cước (`Cash`/`Bank Transfer`/`Card`/`Cheque`), hoàn cọc & hoàn phụ phí |
| **Admin** | `admin.demo` | Companion Read-Only: KPI tổng quan, cảnh báo thiếu tồn kho theo nhu cầu thực, danh mục gói cước/thiết bị & danh bạ khách hàng/nhân sự |

---

## 4. Kiểm thử Push Notification (Firebase FCM)

App đã được kết nối sẵn với dự án Firebase **`nexus-service-pmn-2026`** (`android/app/google-services.json`, `lib/firebase_options.dart`, `lib/core/notifications/nexus_push_service.dart`):

1. Mở app trên thiết bị/máy ảo có Google Play Services, bấm **Allow** khi Android hỏi quyền thông báo (xuất hiện ngay sau Splash).
2. Xem **Logcat** lọc từ khóa `[NexusPush]` để lấy `FCM Registration ID` và xác nhận các topic đã đăng ký:
   - Topic chung: `nexus_all`
   - Topic tự động theo vai trò đang đăng nhập: `nexus_role_customer`, `nexus_role_retail`, `nexus_role_technical`, `nexus_role_techlead`, `nexus_role_billing`, `nexus_role_admin`
3. Mở **Firebase Console → Messaging** (`nexus-service-pmn-2026`), gửi thử thông báo tới topic `nexus_all` hoặc `nexus_role_*` (hỗ trợ cả lúc đang mở app, chạy nền, lẫn vuốt tắt app khỏi đa nhiệm).

---

## 5. Kiểm tra chất lượng & Chạy Test

### Phân tích tĩnh & Widget/Unit Test (offline, không cần backend)
```powershell
flutter analyze
flutter test
```
- `test/widget_test.dart`: kiểm thử Splash, Auth/Role Redirect Guards, toàn bộ **7 shell / 23 route** ở viewport `390x844` với `MockNexusRepository`.
- `test/nexus_push_service_test.dart`: kiểm thử lọc deep-link route an toàn cho FCM.
- `test/live_backend_smoke_test.dart`: tự động **skip** khi chạy offline.

### Live E2E Smoke Test (cô lập, không chạm Docker SQL Server `:5168`)
`test/live_backend_smoke_test.dart` có chốt chặn cứng **từ chối cổng `5168`** để bảo vệ dữ liệu Docker SQL Server thật. Khi cần chạy E2E thật, bật một bản `Nexus.Api` tạm dùng SQLite trên cổng riêng (ví dụ `5178`) rồi chạy:
```powershell
flutter test test/live_backend_smoke_test.dart --dart-define=RUN_LIVE_SMOKE=true --dart-define=API_BASE_URL=http://127.0.0.1:5178
```

---

## 6. Cấu trúc thư mục chính

```text
lib/
├── main.dart                         # Khởi tạo app, GoRouter, FCM post-splash
├── firebase_options.dart             # Cấu hình FlutterFire Android (com.nexus.service)
├── core/
│   ├── data/                         # Models, Repository interface, Live & Mock repositories
│   ├── network/                      # Dio client, CookieJar, CSRF single-flight, ProblemDetails
│   ├── notifications/                # NexusPushService (FCM + local notifications + role topics)
│   ├── router/                       # GoRouter 7 shells / 23 routes + RBAC redirect guards
│   ├── state/                        # NexusSessionController & NexusScope
│   ├── theme/                        # Apple Light Bento color/typography/input/chip tokens
│   └── widgets/                      # BentoCard, LiquidGlassNavBar, StatusPill, ActivityRing, Sheets
├── features/
│   ├── splash/                       # Android 12+ animated splash
│   ├── public/ & auth/               # Home, Plans, Public Track, Sign In, Register
│   ├── customer/                     # Overview, Orders, Bills
│   ├── retail/                       # Customers, Orders (1-step store orders), Collections
│   ├── technical/ & techlead/        # Survey, Install, Review & Price, Activate, Lifecycle
│   ├── billing/                      # Accounts, Confirmations, Deposits & Refunds
│   ├── admin/                        # Read-only Executive Overview, Catalog, Directory
│   └── shared/                       # OrderDetailSheet, BillingSheets, WorkflowEvidenceWidgets
└── mock/                             # Dữ liệu mẫu phục vụ offline widget tests
```

---

## 7. Khắc phục lỗi thường gặp

| Triệu chứng | Nguyên nhân & Cách xử lý |
| :--- | :--- |
| App báo không kết nối được server / timeout | Kiểm tra backend đang chạy cổng `5168` và chạy lại `adb reverse tcp:5168 tcp:5168` |
| Máy ảo Android mở app bị màn hình đen | `WindowManager`/`SurfaceFlinger` của emulator bị kẹt Quick Boot snapshot → mở **Device Manager → `⋮` → Cold Boot Now**, sau đó chạy lại `adb reverse tcp:5168 tcp:5168` |
| Lỗi Gradle `this and base files have different roots` trên Windows | Giữ `kotlin.incremental=false` trong `android/gradle.properties` (xảy ra khi Pub Cache ở ổ `C:` và project ở ổ `D:`) |
| Không nhận được Push Notification trên máy ảo | Đảm bảo AVD có **Google Play / Google APIs** và đã bấm **Allow** quyền thông báo Android 13+ |
