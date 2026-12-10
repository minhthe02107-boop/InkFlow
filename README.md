# InkFlow — Ứng dụng ghi chú Apple Pencil cho iPadOS

**InkFlow** là ứng dụng ghi chú native cho iPad (iPadOS 16+) được xây dựng bằng **SwiftUI + UIKit (`PencilKit` + `PDFKit`)**, hỗ trợ viết Apple Pencil độ trễ thấp, ghi chú trực tiếp trên PDF, quản lý thư mục môn học và tự động lưu dữ liệu ngay trong ứng dụng **Tệp (Files)** của iPad.

## Tính năng chính (Bản 1.0)
- **Viết / vẽ mượt bằng Apple Pencil (`PencilKit`)**: hỗ trợ lực nhấn, độ nghiêng, chống tì tay (palm rejection), hộp bút chuẩn iPadOS (bút bi, bút máy, dạ quang, tẩy, chọn vùng lasso, thước kẻ), nút chuyển nhanh giữa chế độ *chỉ vẽ bằng bút (ngón tay để cuộn/zoom)* và *vẽ bằng tay*.
- **Quản lý thư mục / môn học**: thanh sidebar trái giống Notability, tạo thư mục với màu & biểu tượng riêng, tìm kiếm ghi chú.
- **Mẫu giấy & thêm trang linh hoạt**: giấy trắng, kẻ ngang, ô ly, chấm bi; thêm trang dọc không giới hạn.
- **Khoanh vùng Copy & Hỏi AI (`✨`)**: bấm biểu tượng `✨` trên thanh công cụ rồi kéo Apple Pencil khoanh bất kỳ bài tập, công thức viết tay hay đoạn PDF nào → tự động chụp nét + copy vào Clipboard để dán sang ChatGPT/Gemini, hoặc hỏi trực tiếp ngay trong app qua **Gemini API** (miễn phí).
- **Nhập & xuất PDF**: nhập file PDF từ ứng dụng Files để viết đè trực tiếp lên từng trang và xuất lại thành PDF hoàn chỉnh để chia sẻ.
- **An toàn dữ liệu**: toàn bộ ghi chú được lưu trong thư mục `InkFlow` của ứng dụng **Tệp (Files)** trên iPad — không lo mất bài khi cập nhật app hoặc gia hạn chứng chỉ.

---

## Cách build file `.ipa` từ máy Windows (không cần máy Mac)

1. Tạo một repository mới trên **GitHub** (khuyên dùng **Public** để được miễn phí không giới hạn phút build macOS).
2. Mở PowerShell tại thư mục dự án `InkFlow` và đẩy code lên GitHub:
   ```powershell
   git init
   git add .
   git commit -m "Initial InkFlow iPad app"
   git branch -M main
   git remote add origin https://github.com/<TEN_GITHUB_CUA_BAN>/InkFlow.git
   git push -u origin main
   ```
3. Mở tab **Actions** trên GitHub → chọn workflow **Build iPad IPA** (đợi khoảng 3–5 phút).
4. Khi chạy xong (dấu tích xanh), cuộn xuống mục **Artifacts** và tải **InkFlow-iPad-IPA** về → giải nén để lấy file `InkFlow.ipa`.

---

## Cách cài lên iPad & tự động gia hạn

### Cách 1: SideStore + Tự động hóa Shortcuts *(Miễn phí, không cần máy tính mỗi tuần)*
1. Cài **SideStore** lên iPad lần đầu theo hướng dẫn trang chủ `sidestore.io`.
2. Copy file `InkFlow.ipa` sang iPad (qua iCloud Drive / AirDrop / Google Drive) rồi mở bằng **SideStore** để cài.
3. Trong ứng dụng **Phím tắt (Shortcuts)** trên iPad → tab **Tự động hóa** → tạo lịch chạy mỗi 3 ngày (lúc sạc pin & có Wi-Fi) để tự gọi **Refresh All Apps** của SideStore.

### Cách 2: AltStore + AltServer *(Miễn phí, nếu bạn bật máy Windows hàng ngày)*
1. Cài **AltServer** trên Windows và **AltStore** trên iPad.
2. Mở `InkFlow.ipa` bằng AltStore trên iPad.
3. Bật **Background Refresh** trong AltStore; chỉ cần máy Windows và iPad chung Wi-Fi, app sẽ tự gia hạn ngầm.
