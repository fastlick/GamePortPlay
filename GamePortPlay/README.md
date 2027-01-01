# GamePort Play 3.0.0 • iPhone ARM64, iOS 18+

Modified by GamePort, 2027-01-01. This is an unofficial, modified build of LiveContainer 3.8.18, distributed under GNU AGPL v3, without warranty. Original copyright notices and license are retained. Source and build scripts accompany the IPA. The separate app identifier com.fastlick.gameport.play.host keeps v2.0 data separate. Do not install over an existing LiveContainer installation. Both register the same URL scheme.

## Game native 3.0

Trong Play → Game native, mở Strike hoặc Circuit. Hai trò chơi Swift được biên dịch trước cùng launcher, dùng chung chữ ký của ứng dụng và lưu kỷ lục hoặc màn chơi trên máy. Ký cả ứng dụng với hồ sơ phù hợp trước khi cài.

Chọn IPA từ Tệp để đọc Info.plist và phần đầu Mach-O ngay trên máy. Có thể chọn nhiều IPA. Báo cáo chỉ mô tả cấu trúc, không xác thực chữ ký, DRM hay khả năng chơi. Với IPA có www hoặc public, mục HTML5 chỉ sử dụng nội dung web tương thích.

Ad Hoc thiếu get-task-allow không dùng được đường chạy khách của LiveContainer. Một executable ARM64 độc lập có vòng đời ứng dụng và tài nguyên riêng. Để tích hợp thêm game theo cách của Strike và Circuit, cần mã nguồn hoặc thư viện iOS được phép tích hợp với giao diện khởi chạy phù hợp, sau đó build và ký lại launcher. Chưa hỗ trợ khởi chạy trực tiếp FIFA 21 hoặc Watch Dogs từ IPA.

## Sử dụng

Trong trang game, chọn Cài nhanh → Tải và thiết lập rồi xác nhận nguồn. Play xử lý liên kết HTTPS trả thẳng tệp IPA, ZIP, RAR, IMG hoặc ISO. Khi tải nền xong, mở lại tab Play để tiếp tục. Với GoFile, DropDrive và Buzzheavier, chọn nút nguồn trong Cài nhanh, xác minh nếu cần, chọn tệp, giữ trang mở rồi xác nhận Nhập. Nếu trang không chuyển tệp cho WebKit, dùng Safari và Chọn IPA và Data từ Tệp. Không hỗ trợ mọi chuyển hướng hoặc cửa sổ bật lên. Không thay IPA đã có. Bản nhập mới được gán khi LiveContainer ký thành công.

Quy tắc mặc định trong Documents của vùng dữ liệu đã chọn là romfs.img cho org.nxnative.*, Local Disc.iso cho com.portlibrary.localdisc và The Amazing Spider-Man 2.iso cho org.tasm2recomp.ios. Đây là quy tắc dựa trên phân tích tĩnh. Hãy kiểm tra đúng tệp cho từng phiên bản. File được chuyển từ kho tải vào vùng game, không ghi đè. Dữ liệu chưa nhận diện vẫn ở kho tải.


Ký IPA bằng phương thức tương thích với LiveContainer, giữ các extension cần thiết. Mở Settings để thiết lập ký JIT-less trong ứng dụng. Chỉ nhập game bạn tin cậy và có quyền sử dụng. Mã khách có thể truy cập dữ liệu khác trong ứng dụng này. Không nhập ứng dụng ngân hàng, mật khẩu hoặc tài khoản nhạy cảm.

Vào IPA, nhấn + để nhập từng tệp. Để thử lại với IPA hoặc Data đã tải trong Play, chọn Tệp → game → Tải về → Thao tác → Thiết lập cho game. Mở thử từ kho IPA. Trong Play chọn game → Thiết lập chơi → chọn IPA vừa nhập. Có thể thêm game riêng bằng dấu + ở Thư viện. Không gán game bị ẩn, khóa hoặc cần JIT. Nút Chơi gửi yêu cầu nội bộ không JIT qua bộ quản lý IPA. Nếu game không tương thích, đừng coi việc nhập thành công là đã chơi được. Dữ liệu trong Documents/GamePort tách khỏi thư mục khách. Save và mod cần sao chép thủ công vào đúng nơi game hỗ trợ.

## Reproduction

From https://github.com/fastlick/GamePortPlay/tree/main/GamePortPlay, use a clean checkout of https://github.com/LiveContainer/LiveContainer at 527ea7ec64b4a2ac9de4016cc7d20969a32e81f1 with submodules in a sibling Host directory. Run bash build.sh ../Host on a macOS runner with Xcode. The source archive includes a pristine Host snapshot, the pinned litehook dependency, Package.resolved, integration script and GamePort source. From an extracted archive run cd Source/GamePortPlay and then bash build.sh ../Host. Use a fresh extraction each time. The script checks the bundled source manifest before applying changes. The overlay modifies app identity, icon, default navigation, internal guest request routing and download callbacks. LiveContainer remains responsible for signing and guest launch. No signing identity, guest game or separate SideStore distribution is packaged. Use trusted IPA files only. See https://livecontainer.github.io/ for upstream documentation.

### Data trong 2.9.0

ZIP, RAR và RAR5 đơn phần được giải nén bằng libarchive hệ thống. Giữ gói gốc. Cần dung lượng cho cả hai bản và 512 MiB dự phòng. Tối đa 128 mục cấp đầu, 50.000 mục tổng cộng và 96 GiB sau giải nén. Không tự xử lý gói có mật khẩu, nhiều phần, lồng nhau hoặc nhiều IPA. Chỉ nhập gói tin cậy có quyền sử dụng.

Mỗi game có thể lưu thư mục đích riêng trong Documents ở Cài nhanh → Thư mục Data. Nếu chưa nhận diện được đường dẫn, kiểm tra hướng dẫn của bản port trước khi lưu. Giữ nguyên cây thư mục, tự gắn vào Documents khi gói có tiền tố Documents chung và chưa cấu hình đường dẫn khác, không hợp nhất thư mục trùng tên. Đường dẫn được lưu không chứng minh game tương thích. Các bản port cần Library hoặc cấu trúc riêng có thể cần thao tác thủ công.

### Certificate Manager 2.9.0

Trong Cài đặt hoặc Cài nhanh, chọn Certificate Manager, chọn tệp .p12 hoặc .pfx chứa khóa riêng và nhập mật khẩu trên iPhone. Mục này kiểm tra khóa, Team ID và ngày hết hạn. Dùng Chẩn đoán JIT-less để kiểm tra thêm. Chứng chỉ ngoài được ưu tiên trên máy này. Xóa chứng chỉ ngoài để dùng lại cấu hình gốc. Không gửi mật khẩu hay tệp khóa lên GitHub.

Nếu thiếu get-task-allow, hãy ký lại GamePort Play bằng chứng chỉ Apple Development và provisioning profile development hợp lệ cho thiết bị. Việc nhập chứng chỉ bên trong ứng dụng không thay đổi chữ ký bản cài. Sao lưu dữ liệu trước khi đổi phương thức ký. Chỉ chạy IPA tin cậy.

Trong Certificate Manager, chọn P12 hoặc PFX rồi chọn hồ sơ .mobileprovision tương ứng. Nhập UDID nếu muốn đối chiếu danh sách thiết bị. Lưu cặp tệp trong Keychain và chọn Dùng để ký IPA. Các cặp khác Team ID chỉ lưu để đối chiếu. Ứng dụng kiểm tra thông tin XML và so khớp chứng chỉ DER, không xác thực chữ ký CMS hoặc kết luận tình trạng thu hồi từ tệp. Hồ sơ không thay thế chữ ký hay hồ sơ của bản cài. Tệp .mobileconfig chỉ được xem danh sách thành phần. Không gửi tệp riêng hoặc mật khẩu lên GitHub.

### Chuyển Team ID trong 2.5

Chọn Certificate Manager → Hướng dẫn chuyển Team ID. Đối chiếu App ID (cả wildcard), ngày hết hạn, loại hồ sơ và UDID nhập tay. Hồ sơ nhúng liệt kê các chứng chỉ được phép, không chứng minh chứng chỉ nào đã ký ứng dụng. Không gửi P12 lên GitHub. Sao lưu dữ liệu trước khi đổi Team. Dùng chứng chỉ Apple Development hợp lệ để ký GamePort Play và các extension với hồ sơ tương ứng của Team đích, sau đó nhập lại P12 trên thiết bị. Bản 2.6 hỗ trợ ký bản sao ngay trên thiết bị. Không sử dụng hai Team đồng thời.

Kích hoạt chứng chỉ trùng Team của bản cài rồi bấm Kiểm tra JIT-less. Nếu đạt, chọn từng game để xác nhận ký lại bằng LiveContainer. Game ẩn, bị khóa, đang chạy, tắt ký hoặc cần JIT không thể ký lại từ đây. Bài kiểm tra dùng thư viện mẫu, không bảo đảm tương thích với mọi IPA.

### Ký bản sao 2.6

Certificate Manager → chọn cặp P12 và hồ sơ Apple Development → Ký bản sao GamePort Play. Dùng khóa bạn có quyền sử dụng, UDID của máy đích và Bundle ID riêng. Bản xuất dùng Team đích, không sửa bản cài hoặc chuyển dữ liệu. Sau khi xác thực chủ thiết bị, trình ký kiểm tra chứng chỉ trực tuyến và ký các thư viện, framework, extension và ứng dụng trong thư mục tạm. Nếu giữ extension cần một hồ sơ bao phủ tất cả ID. Bản sao chỉ yêu cầu quyền cơ bản nên các tính năng phụ thuộc App Groups có thể không hoạt động. Lưu IPA trước khi rời màn hình. Hồ sơ bên trong có thể chứa UDID. Không chia sẻ công khai. Cài đặt là bước riêng do iOS xác minh. Chưa xác nhận trên máy thật.

### 2.7 — Cài qua HTTPS và chuyển dữ liệu

Sau khi ký bản sao, chọn Cài qua HTTPS. Cần thư mục HTTPS riêng do bạn quản lý, cho phép PUT và DELETE bằng Bearer token và GET trực tiếp bằng URL ngẫu nhiên, không chuyển hướng. Cấu hình tự hết hạn, bảo vệ nhật ký và xóa ngay sau khi cài. IPA chứa hồ sơ có thể chứa UDID. Không gửi P12, mật khẩu hoặc dữ liệu game. Sau khi kiểm tra tệp tải xuống, GamePort mở yêu cầu cài qua itms-services. Đây là tính năng thử nghiệm. iOS có thể từ chối bản ký Development. Không có máy chủ thì dùng Lưu IPA vào Tệp.

Trên bản nguồn 2.7, mở Play → biểu tượng thanh trượt → Chuyển game và Data → Chuẩn bị chuyển dữ liệu. Giữ nguyên thư mục. Trên bản đích mới, vào cùng mục và cấp quyền đọc thư mục gốc bản cũ qua Tệp. Chỉ chọn thư mục do bạn quản lý. Danh sách SHA-256 phát hiện thay đổi, không xác thực nguồn. Không ghi đè dữ liệu đang có. Sau khi chuyển, mở lại ứng dụng rồi nhập chứng chỉ và ký lại game. Giữ bản cũ đến khi kiểm tra đủ save. Xóa danh sách kiểm tra ở bản cũ khi hoàn tất. Không chuyển Keychain, App Group, tweak, ứng dụng ẩn hoặc khóa, thư mục ngoài. Kho GamePort có thể chứa tệp tải về riêng tư. Nếu iOS không cho chọn thư mục hoặc có liên kết tượng trưng, thao tác có thể thất bại.

### 2.9.0 — Chọn chứng chỉ

Nếu Tệp hiển thị mục bị mờ, mở Certificate Manager → Chọn thư mục chứa chứng chỉ. Chọn thư mục rồi bấm Mở và chọn tên tệp trong GamePort Play. Đọc trực tiếp hồ sơ để xem loại, không cần mật khẩu. Chỉ cấp quyền cho thư mục chứa tệp cần nhập.

### 2.8 • Mở game đã cài

Khi bản cài GamePort Play thiếu get-task-allow, tab Play chuyển sang mở game native đã cài riêng. LiveContainer JIT-less vẫn cần Apple Development với quyền thích hợp. Game phải tự hỗ trợ chạy không JIT. GamePort không thay đổi chữ ký hoặc yêu cầu JIT của game.

Vào Play → game → Cấu hình khởi chạy → Game đã cài → Tìm liên kết trong IPA. Chọn scheme mở game và lưu. Không dùng scheme đăng nhập. Nếu game không khai báo scheme hoạt động, tạo phím tắt Mở ứng dụng trong Phím tắt, chọn game rồi lưu tên phím tắt trong GamePort. IPA tải về chỉ được lưu và quét Info.plist. Cài đặt và nhập dữ liệu vào sandbox riêng là các bước độc lập.

### 2.9 • Chơi trực tiếp

Play → Chơi trực tiếp → Thử hai game mẫu. Orbit dùng thao tác chạm để đổi hướng, lấy điểm vàng và tránh điểm đỏ. Pulse yêu cầu chạm các vòng sáng trước khi hết giờ. Cả hai IPA mẫu do dự án tự tạo, không cần cài riêng.

Nhập nhiều IPA tin cậy từ Tệp. Chỉ sử dụng nội dung HTML5 độc lập trong Payload/*.app/www/index.html hoặc public/index.html, tối đa 2 GiB giải nén cho mỗi gói. Game chạy bằng WKWebView, không cần người dùng bật JIT, không dựa vào LiveContainer hay get-task-allow. WebKit tự quản lý thực thi JavaScript. Không chạy Mach-O của IPA, không hỗ trợ plugin native, dịch vụ từ xa hay game buộc phải dùng JIT. Bộ lọc mạng không phải bảo đảm cách ly tuyệt đối. Không nhập game không rõ nguồn gốc. Dữ liệu game web được quản lý riêng, chưa nằm trong quy trình chuyển dữ liệu 2.7.
