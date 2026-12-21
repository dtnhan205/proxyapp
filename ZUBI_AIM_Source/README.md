# ZUBI AIM

![ZUBI AIM icon](branding/ZUBI_AIM_Icon.png)

Phiên bản 1.0.7 (8). Bản thiết kế lại từ source proxyapp do người dùng cung cấp.
Giao diện đen graphite, vàng chanh, logo Z mới và khung vuông cắt góc.
Trang chủ, menu, toggle, màn hình nhập key và các màn phụ dùng chung bộ giao diện.

## Build IPA

Yêu cầu macOS và Xcode có iOS SDK. Mở `AppNew/ThreeOneOSFive.xcodeproj`,
chọn scheme **ZUBIAIM**, hoặc chạy tại thư mục gốc:

```sh
bash tools/build_ipa.sh
```

Kết quả: `build/ZUBI_AIM.ipa` và `build/build-report.json`.
GitHub Actions cung cấp workflow **Build ZUBI AIM**.
IPA được build unsigned và cần ký trước khi cài. Source không kèm chứng chỉ.

## Cài đặt và cấu hình

Luồng máy chủ, xác thực key và chức năng thiết bị theo source gốc được giữ.
Bundle ID `com.apple.mobile.MobileHouseArrest` được giữ vì luồng hệ thống hiện tại
phụ thuộc vào ID này. Cài bản này có thể thay thế app gốc trên cùng thiết bị.
Build thành công không xác nhận key được máy chủ chấp nhận hoặc app chạy trên máy thật.

## iOS 26–27

Đường truy cập iOS 26–27 dùng `worse_query` qua App Group + MCM container lookup,
theo code PROXY IPA OB56. Bản build này đã bỏ hoàn toàn LocalDevVPN, RemotePairing
và Airlift tunnel: app không mở VPN, không phát Bonjour, không cần file pairing.
Chỉ cần ký IPA với entitlement App Group `group.com.proxyvip.shared`.

Icon SVG gốc nằm trong `branding/`. Để tạo lại PNG, cài Pillow rồi chạy
`python3 tools/make_zubi_assets.py`. Đổi màu và shape trong
`AppNew/ThreeOneOSFive/views/DesignSystem.swift`; đổi nhãn tab trong `tools/gen_branding.py`.

## Ghi công và giấy phép

Mã gốc 3105 được phát triển bởi YangJiii; xem tài liệu upstream trong `AppNew/README.md`,
`LICENSE` và `THIRD_PARTY_NOTICES.md`. Các phần ghi công của upstream được giữ.

Trang chính chỉ có trạng thái thiết bị và danh sách game. Đã bỏ DNS Antiban, phản hồi client và các khối hướng dẫn.

Menu game đã bỏ toàn bộ khối Hệ thống Antiban / SAFE V2, nút kích hoạt và tiến trình của nút này.

Máy chủ mới: https://cheatproxyvip.click. Khóa ký phản hồi được tách riêng cho server mới.
Dữ liệu SUBI AIM trên server mới để trống theo yêu cầu; đăng ký build token trong ZUBI_AIM_Server.json rồi tạo key trước khi dùng app.
