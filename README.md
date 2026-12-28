# Sét Nhí và thú cưng

Robot chiến binh chibi **Sét Nhí**, một chú **corgi** ú và một con **mèo** ngố sống ngay trên màn hình máy tính của bạn. Chúng tự đi lại, chơi với nhau, giật điện nhau, và giúp bạn làm việc. Nhân vật và hình ảnh đều là thiết kế gốc, vẽ hoàn toàn bằng code.

![Sét Nhí với 15 dạng biến hình](docs/bien-hinh.gif)

## Có gì vui

| | |
|---|---|
| ![Đi ngang bị giật điện](docs/giat-dien.gif) | ![Cưỡi corgi](docs/cuoi-corgi.gif) |
| **Giật điện.** Sét Nhí đi ngang là thú cưng run bắn, toé tia điện. | **Cưỡi corgi.** Chạy vài vòng rồi bị hất xuống. |
| ![Phép bay](docs/phep-bay.gif) | ![Trống hội](docs/trong-hoi.gif) |
| **Phép bay.** Pháp Sư nhấc thú cưng lên trời. | **Trống hội.** Cả đám quẩy theo trống. |

Ngoài ra còn vuốt ve, đuổi robot, mèo vồ robot, và các trò của corgi với mèo: rượt nhau, đấm nhau, rình hù, chạy đua, ngủ chung, chơi bóng.

**Đánh bug.** Thỉnh thoảng có bọ bug bò vào màn hình. Sét Nhí đổi dạng liên tục để diệt nó.

![Sét Nhí đánh bug](docs/danh-bug.gif)

**Bắn chữ khi xoá.** Nhấn phím xoá, Sét Nhí bắn vào giữa chữ vừa biến mất. Vụ nổ to nhỏ theo cỡ chữ.

![Bắn chữ khi xoá](docs/ban-chu.gif)

## Giúp được gì

- **Nhắc thông báo** khi app hiện số trên icon ở Dock. Bấm vào robot để mở app đó.
- **Hẹn nhắc việc** và nhắc nghỉ giải lao.
- **Chế độ tập trung:** robot đứng canh, giữ thông báo tới hết giờ.
- **Theo dõi server dev:** báo khi server chạy, bị tắt, hoặc hai project giành một cổng.
- **Thả file vào robot:** ảnh thành bản nhẹ, file khác nén zip, file gốc giữ nguyên.
- **Cảnh báo** pin yếu, máy nóng, ổ đĩa sắp đầy.

![Bảng điều khiển](docs/bang-dieu-khien.png)

Mỗi nhân vật có công tắc riêng, bật tắt tuỳ ý.

## Cài trên Mac

Cần macOS 13 trở lên và Command Line Tools (`xcode-select --install`).

```bash
./run.sh
```

- Bấm icon Sét Nhí trên thanh menu, hoặc bấm chuột phải vào nhân vật, để mở bảng điều khiển.
- Bấm vào nhân vật để chọc, kéo để xách đi, quăng để ném.
- Gỡ: bấm **Thoát** trong bảng điều khiển rồi xoá folder này.

## Cài trên Windows

Bản Windows 10/11 hiện chỉ có corgi và mèo.

1. Trên Mac, chạy `./tools/pack_windows.sh` để tạo `dist/CorgiCursor-Windows.zip`.
2. Trên Windows, giải nén toàn bộ rồi bấm đúp `install.bat`. Gỡ bằng `uninstall.bat`.

Phiên bản Windows hiện tại (0.4) chưa được biên dịch thử.

## Quyền riêng tư

- Mọi thứ chạy trên máy, không gửi gì ra mạng.
- Chỉ đếm số phím, không đọc nội dung bạn gõ. Không đọc nội dung thông báo.
- Riêng **bắn chữ khi xoá** cần quyền Trợ năng (System Settings > Privacy & Security > Accessibility). App chỉ phản ứng với phím xoá và hỏi vị trí con trỏ chữ. Các phần khác không cần quyền nào.
- Sau khi build lại, có thể phải tắt rồi bật lại quyền này. Vì vậy `run.sh` chỉ build khi code thay đổi.

### Bắn chuẩn trong VS Code, Cursor

Các trình soạn code này chỉ cho biết vị trí con trỏ chữ khi bật hỗ trợ trình đọc màn hình, và việc đó làm đổi cách soạn thảo. Vì vậy mặc định Sét Nhí ngắm theo chỗ bạn bấm chuột gần nhất. Muốn bắn đúng từng chữ, thêm dòng này vào `settings.json` của trình soạn code rồi mở lại Sét Nhí:

```json
"editor.accessibilitySupport": "off"
```

## Cấu trúc code

| Nơi | Nội dung |
|---|---|
| `SetNhi/RobotBrain.swift`, `RobotForm.swift` | Hành vi và các dạng của Sét Nhí |
| `SetNhi/PetBrain.swift`, `PetMind.swift`, `Lines.swift` | Hành vi, nhu cầu, câu thoại của corgi và mèo |
| `SetNhi/Encounters.swift` | Robot với thú cưng: giật điện và các trò chung |
| `SetNhi/Duo.swift`, `Ball.swift`, `Foe.swift` | Corgi với mèo, quả bóng, bọ bug |
| `SetNhi/DeleteWatcher.swift`, `ShotPanel.swift` | Bắn chữ khi xoá |
| `SetNhi/BadgeWatcher.swift`, `ServerWatcher.swift`, `SystemWatcher.swift`, `Reminders.swift`, `FileHelper.swift` | Các tính năng hỗ trợ công việc |
| `SetNhi/*Panel.swift`, `FX.swift`, `AppDelegate.swift` | Cửa sổ, hiệu ứng, bảng điều khiển |
| `windows/` | Bản Windows bằng C# 5 |
| `tools/*_render.c` | Mô hình 3D của nhân vật, dựng ra sprite |

Kiểm tra bằng mô phỏng, không mở cửa sổ nào:

```bash
./tools/check.sh
```

Vẽ lại toàn bộ sprite từ code:

```bash
./tools/render_all.sh
```
