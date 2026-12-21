ZUBI AIM — SOURCE / BUILD
Phiên bản: 1.0.7 (8)

Mở AppNew/ThreeOneOSFive.xcodeproj trên macOS, chọn scheme ZUBIAIM.
Build unsigned: bash tools/build_ipa.sh
Kết quả: build/ZUBI_AIM.ipa (chưa ký).
GitHub Actions: workflow Build ZUBI AIM; chạy workflow_dispatch trên nhánh chứa source.

Thiết kế: Graphite / Volt; logo Z hình học; khung vuông cắt góc; toggle vuông;
nền lưới tĩnh; trang chủ, menu, xác thực key và các màn phụ dùng chung theme.
Icon gốc SVG: branding/ZUBI_AIM_Icon.svg. Icon iOS PNG 1024px nằm trong Assets.xcassets.

Bundle ID gốc com.apple.mobile.MobileHouseArrest được giữ vì source sử dụng
ID này trong luồng kết nối hệ thống. Cài bản này có thể thay thế bản gốc.
Máy chủ/key/build token hiện có được giữ theo source; cần key hợp lệ để vào app.
Không kèm chứng chỉ hay provisioning profile. IPA cần ký trước khi cài.
Việc build không xác nhận app chạy trên thiết bị thật hoặc máy chủ chấp nhận key.

iOS 26-27: dùng worse_query (App Group + MCM container lookup) theo PROXY IPA OB56.
Đã bỏ LocalDevVPN/RemotePairing/Airlift tunnel; không cần VPN hay file pairing.
Ký IPA với entitlement App Group group.com.proxyvip.shared.

Đây là bản thiết kế lại từ source proxyapp do người dùng cung cấp.
Ghi công và giấy phép upstream được giữ trong LICENSE và THIRD_PARTY_NOTICES.md.

Trang chính chỉ có trạng thái thiết bị và danh sách game. Đã bỏ DNS Antiban, phản hồi client và các khối hướng dẫn.

Menu game đã bỏ toàn bộ khối Hệ thống Antiban / SAFE V2, nút kích hoạt và tiến trình của nút này.

Máy chủ mới: https://cheatproxyvip.click. Khóa ký phản hồi được tách riêng cho server mới.
Dữ liệu SUBI AIM trên server mới để trống theo yêu cầu; đăng ký build token trong ZUBI_AIM_Server.json rồi tạo key trước khi dùng app.
