using System.Collections.Generic;

namespace CorgiCursor
{
    /// Everything a pet can say. Same text as SetNhi/Lines.swift; change both together.
    sealed class Lines
    {
        public static readonly Lines Corgi = new Lines();
        public static readonly Lines Cat = MakeCat();

        public string[] Idle = { "Sếp ơi, đói.", "Lại lướt Facebook à?", "Deadline kìa, đừng nhìn em.", "Em không béo, em nhiều lông.", "Chân ngắn nhưng tình dài.", "Code chạy chưa mà ngồi cười?", "Xoa đầu em đi.", "Pate đâu?", "Uống nước đi sếp.", "Ngồi thẳng lưng lên!", "Em trông máy cho, sếp đi chơi đi.", "Lương em tháng này đâu?", "Mèo nhà bên nhìn đểu em.", "Con trỏ này ngon không ta?" };
        public string[] Click = { "Bốp!", "Bắt tay cái nào!", "Đập tay!", "Bấm nhẹ thôi." };
        public string[] SpamClick = { "Từ từ thôi sếp!", "Hỏng chuột bây giờ!", "Bình tĩnh, có em đây!" };
        public string[] Poke = { "Á! Chọc gì đó?", "Nhột!", "Ơ kìa, mông em!", "Đụng là đền pate nha." };
        public string[] Love = { "Đúng chỗ đó rồi...", "Thêm nữa đi sếp!", "Sướng rụng lông.", "Yêu sếp nhất!" };
        public string[] Tumble = { "Em cố ý đó.", "Phanh... không... ăn!", "Không ai thấy gì hết nha." };
        public string[] ZoomiesEnd = { "Hết pin!", "Ai vừa chạy vậy?", "Tim em... bay mất rồi." };
        public string[] Dizzy = { "Sao có ba sếp vậy?", "Trời đất quay cuồng...", "Suýt bắt được!" };
        public string[] Pop = { "BÙM!", "Xììììì...", "Cứu em sếp ơiii!" };
        public string[] Alive = { "Hù! Còn sống nè.", "Diễn có đạt không?", "Oscar gọi em đi." };
        public string[] Sneeze = { "HẮT XÌ!", "Ắt... xì! Dính sếp chưa?", "Ai nhắc em vậy?" };
        public string[] Fed = { "Còn nữa không?", "Ngon! Thêm cục nữa.", "Ợ... xin lỗi." };
        public string[] Wake = { "Hả? Em có ngủ đâu!", "Đang mơ thấy pate...", "Lại phải đi à?" };
        public string[] Carry = { "Để em tha cho!", "Ngậm chắc rồi, đi đâu?", "File này vị giấy.", "Shipper corgi đây!" };
        public string[] Held = { "Ơ ơ, bỏ em xuống!", "Bay rồi nè!", "Nhẹ tay, em ú lắm.", "Đi đâu vậy sếp?" };
        public string[] PutDown = { "Chỗ này cũng được.", "Êm ghê.", "Cảm ơn đã đưa em đi.", "Em ở đây luôn nha." };
        public string[] Thrown = { "Áaaaaa!", "Ném em thiệt hả?", "Cứuuuu!" };
        public string[] Nap = { "Ngủ ngon ghê.", "Dậy đi dạo thôi.", "Mơ thấy cục xương to." };
        public string[] TooLate = { "Ơ, em chưa kịp tha!", "Chờ em với!" };
        public string[] Delivered = { "Giao hàng xong!", "Năm sao nha sếp.", "Không rớt chữ nào.", "Ship này tính phí pate." };
        public string[] DragOther = { "Dô ta! Kéo!", "Nặng dữ ta." };
        public string[] Copied = { "Em nhớ giùm rồi.", "Chép bài hả?", "Copy có xin phép chưa?" };
        public string[] Scroll = { "Cuộn từ từ, chóng mặt!", "Tìm gì mà cuộn dữ vậy?" };
        public string[] Busy = { "Máy nóng như em vậy.", "Quạt máy hú kìa sếp!", "CPU đang khóc đó." };
        public string[] Sniffed = { "Mùi ổ cứng, ngon!", "Sạch, cho vào." };
        public string[] Plugged = { "Có điện! Chạy thôi!", "Sạc cho máy, còn em?" };
        public string[] Unplugged = { "Ơ, ai rút sạc?", "Hết được sạc rồi hả?" };
        public string[] BatteryLow = { "Sắp hết pin... em đi đây...", "Sạc... cho... em..." };
        public string[] WokeUp = { "Sếp quay lại rồi!", "Dậy rồi hả? Nhớ sếp ghê." };
        public string[] TypeFast = { "Gõ như bay luôn!", "Khói bàn phím rồi kìa!", "Em theo không kịp!" };
        public string[] TypeLong = { "Viết tiểu thuyết hả sếp?", "Mỏi tay chưa? Nghỉ xíu đi." };
        public string[] OpenMusic = { "Nhạc lên! Quẩy!", "DJ corgi xin chào!" };
        public string[] OpenGame = { "Chơi game kìa! Em méc sếp lớn.", "Cho em chơi với!" };
        public string[] OpenCode = { "Bug ơi, ta tới đây!", "Code hả? Húuuu~" };
        public string[] OpenChat = { "Nhắn cho crush hả?", "Tám với ai đó?" };
        public string[] OpenBrowser = { "Lại lướt web hả?", "Tìm ảnh corgi đi sếp." };
        public string[] OpenArt = { "Vẽ em đi sếp!", "Hoạ sĩ tới!" };
        public string[] OpenOffice = { "Thôi xong, phải làm việc.", "Báo cáo hả? Em lăn ra đây." };
        public string[] Hungry = { "Đói... cho em cục xương đi.", "Bụng em kêu nè, nghe không?", "Sếp ăn gì đó? Chia em với." };
        public string[] Bored = { "Chán quá, chơi với em đi.", "Ném bóng đi sếp!", "Có ai rượt em không?" };
        public string[] Sleepy = { "Mắt em díp lại rồi...", "Cho em chợp mắt xíu." };
        public string[] Snack = { "Đào được cục xương nè!", "Em giấu từ hôm qua đó." };
        public string[] Perched = { "Trên này mát ghê.", "Em thấy hết màn hình luôn!", "Cửa sổ này chắc không ta?" };
        public string[] Ride = { "Ú oà, xe chạy!", "Từ từ, em đang đứng!", "Đi đâu vậy sếp?" };
        public string[] Falling = { "Áaaaa, cửa sổ đâu?", "Ủa hụt chân!" };
        public string[] Landed = { "May quá." };
        public string[] Sulk = { "Hứ!", "Ném em hoài, em dỗi.", "Không chơi với sếp nữa." };
        public string[] Forgive = { "Thôi được, tha cho đó.", "Vuốt nữa thì hết dỗi." };
        public string[] Fetch = { "Bóng! Bóng! Bóng!", "Để em nhặt!", "Của em!" };
        public string[] Brought = { "Nè, ném nữa đi!", "Em nhặt về rồi!", "Giỏi chưa? Khen đi." };
        public string[] Batted = { "Bụp!", "Lăn đi nè!" };
        public string[] Morning = { "Chào buổi sáng sếp!", "Cà phê chưa sếp?" };
        public string[] Noon = { "Trưa rồi, ăn gì đi sếp.", "Ăn trưa nhớ chừa em." };
        public string[] Hello = { "Em tới rồi đây!", "Nhớ em không?" };
        public string[] Night = { "Khuya rồi, ngủ đi sếp.", "Giờ này còn thức hả?" };
        public readonly Dictionary<Trick, string[]> ForTrick = new Dictionary<Trick, string[]>
        {
            { Trick.Twerk, new[] { "Mông em xịn không?", "Lắc lắc lắc!", "Quẩy lên!" } },
            { Trick.Dance, new[] { "Nhạc đâu, bật lên!", "Hai chân luôn nè!", "Sàn này của em." } },
            { Trick.Howl, new[] { "Húuuuu~", "Bài này tặng sếp!", "Tối nay em là ca sĩ." } },
            { Trick.Moonwalk, new[] { "Hee-hee!", "Đi lùi cho sang." } },
            { Trick.Zoomies, new[] { "YAAAAA!", "Tránh ra tránh ra!", "Tự nhiên sung quá!" } },
            { Trick.TailChase, new[] { "Đứng lại, cái đuôi!", "Ai theo sau em vậy?" } },
            { Trick.Balloon, new[] { "Hít... một hơi... sâu...", "Em đang bay nè!" } },
            { Trick.PlayDead, new[] { "Ặc! Trúng đạn!", "Nói với pate... em yêu nó..." } },
            { Trick.Scoot, new[] { "Lau nhà giúp sếp.", "Ngứa quá, đừng nhìn!", "Thảm này êm ghê." } },
            { Trick.Fart, new[] { "Ủa, ai xì vậy?", "Không phải em nha!", "Ghế kêu đó, thề." } },
            { Trick.Roll, new[] { "Gãi bụng đi sếp!", "Ăn vạ đây!", "Hôm nay em nghỉ." } },
            { Trick.Eat, new[] { "Măm măm măm!", "Của em, đừng nhìn!" } },
        };

        static Lines MakeCat()
        {
            Lines l = new Lines();
            l.Idle = new[] { "Meo?", "Tui đang nghĩ... quên rồi.", "Cá đâu?", "Cái hộp nào vừa tui không?", "Tui là hổ đó nha.", "Sếp là ai vậy?", "Tường này nhìn hay ghê.", "Hồi nãy tui định làm gì ta?", "Con chó kia nhìn ngố ghê.", "Đẩy cái ly xuống được không?" };
            l.Click = new[] { "Cạch!", "Bộp!", "Bắt được rồi!" };
            l.SpamClick = new[] { "Meoooo! Từ từ!", "Đếm không kịp!" };
            l.Poke = new[] { "MÉO!", "Ủa, ai chọc?", "Đụng vô là cào nha.", "Hết hồn chim én!" };
            l.Love = new[] { "Grừ grừ grừ...", "Được, cho phép vuốt.", "Thêm chút nữa thôi đó." };
            l.Tumble = new[] { "Mèo luôn đáp bằng chân... ủa?", "Tui tính trước rồi." };
            l.ZoomiesEnd = new[] { "Ủa sao tui chạy?", "3 giờ sáng hả?" };
            l.Dizzy = new[] { "Hai con chó?!", "Sao trần nhà ở dưới?", "Meo... ọe..." };
            l.Pop = new[] { "BÙM!", "Xììì... meo!" };
            l.Alive = new[] { "Còn tám mạng.", "Meo! Hù!" };
            l.Sneeze = new[] { "Ắt mèo!", "HẮT MEO!" };
            l.Fed = new[] { "Vị cá!", "Xương hả? Tui là mèo mà." };
            l.Wake = new[] { "Meo... sáng rồi hả?", "Đang mơ thành hổ." };
            l.Nap = new[] { "Ngủ có 5 phút hà.", "Tui ngủ đâu có ngáy." };
            l.Held = new[] { "Meooo! Thả tui ra!", "Tui là chất lỏng.", "Ủa, sàn đâu?", "Dài chưa nè." };
            l.PutDown = new[] { "Rồi, chỗ này của tui.", "Cảm ơn, đồ hầu.", "Ủa đây là đâu?" };
            l.Thrown = new[] { "MÉOOOOO!", "Tui biết bayyyy!" };
            l.Busy = new[] { "Máy ấm ghê, nằm lên được không?", "Quạt kêu như tui ngáy." };
            l.Scroll = new[] { "Chữ chạy! Bắt nó!", "Meo... chóng mặt." };
            l.Plugged = new[] { "Dây kìa! Cắn được không?", "Điện vô, tui chạy!" };
            l.Unplugged = new[] { "Trả sợi dây cho tui.", "Ai lấy dây của tui?" };
            l.BatteryLow = new[] { "Hết pin... mạng thứ chín...", "Meo... tối thui..." };
            l.WokeUp = new[] { "Ai vậy? À, sếp.", "Meo! Cơm đâu?" };
            l.Sniffed = new[] { "Không phải cá.", "Mùi sắt, chê." };
            l.OpenMusic = new[] { "Nhạc này tui hát được. MÉOOO!", "Lắc cái đuôi nào." };
            l.OpenGame = new[] { "Bấm giùm tui nút đó!", "Cho tui phá với." };
            l.OpenCode = new[] { "Tui đi ngang bàn phím nha.", "Bug là con gì, ăn được không?" };
            l.OpenChat = new[] { "Gửi hình tui đi.", "Nói xấu tui hả?" };
            l.OpenBrowser = new[] { "Tìm video mèo đi.", "Con trỏ kìa! Bắt!" };
            l.OpenArt = new[] { "Vẽ tui thành hổ nha.", "Tui để dấu chân lên được không?" };
            l.OpenOffice = new[] { "Chán. Tui nằm.", "Excel có cá không?" };
            l.Hungry = new[] { "Meo! Chén tui trống trơn.", "Cá. Ngay. Bây giờ.", "Tui sắp tan biến vì đói." };
            l.Bored = new[] { "Chán. Đẩy ly nước xuống nha?", "Có gì để vờn không?" };
            l.Sleepy = new[] { "Mí mắt nặng quá...", "Ngủ ngày cày đêm." };
            l.Snack = new[] { "Ủa, ai để cá ở đây?", "Săn được rồi! Tui là hổ mà." };
            l.Perched = new[] { "Trên cao này là của tui.", "Nhìn xuống đám phàm nhân.", "Cửa sổ này ấm." };
            l.Ride = new[] { "Đừng nhúc nhích ngai vàng của tui!", "Meo! Động đất!" };
            l.Falling = new[] { "MÉO! Sàn đâu?!", "Tui cố ý nhảy đó!" };
            l.Landed = new[] { "Đáp bằng bốn chân. Dễ ợt.", "Mèo mà, lo gì." };
            l.Sulk = new[] { "Hừ. Đồ hầu tồi.", "Tui không quen ông.", "Đừng nói chuyện với tui." };
            l.Forgive = new[] { "Tạm tha. Vuốt tiếp.", "Grừ... thôi được." };
            l.Fetch = new[] { "Con mồi!", "Cái gì lăn lăn kìa!" };
            l.Brought = new[] { "Tui không phải chó nha." };
            l.Batted = new[] { "Bộp!", "Chết nè, bóng!", "Tui thắng trái bóng." };
            l.Hello = new[] { "Meo. Tui dọn vô ở luôn.", "Đây là nhà tui." };
            l.Morning = new[] { "Meo! Đói từ 5 giờ sáng." };
            l.Noon = new[] { "Trưa rồi, ngủ thôi." };
            l.Night = new[] { "Giờ này tui mới tỉnh nè." };
            l.ForTrick[Trick.Twerk] = new[] { "Lắc cho con chó coi.", "Đuôi tui đẹp hơn." };
            l.ForTrick[Trick.Dance] = new[] { "Meo meo meo~", "Nhảy bằng chín mạng!" };
            l.ForTrick[Trick.Howl] = new[] { "MÉOOOO~", "Giọng ca vàng xóm này." };
            l.ForTrick[Trick.Zoomies] = new[] { "3 GIỜ SÁNG RỒI!", "Có ma! Chạy!" };
            l.ForTrick[Trick.TailChase] = new[] { "Con rắn này theo tui hoài!", "Bắt được là biết tay." };
            l.ForTrick[Trick.Balloon] = new[] { "Hít... meo...", "Tui bự lên nè!" };
            l.ForTrick[Trick.PlayDead] = new[] { "Mất một mạng...", "Meo... vĩnh biệt cá..." };
            l.ForTrick[Trick.Scoot] = new[] { "Thảm này của tui.", "Đừng có nhìn!" };
            l.ForTrick[Trick.Fart] = new[] { "Con chó làm đó.", "Tui là quý tộc, không có đâu." };
            l.ForTrick[Trick.Roll] = new[] { "Bụng nè. Bẫy đó.", "Gãi đi, tui cắn." };
            l.ForTrick[Trick.Eat] = new[] { "Cái này đâu phải cá!", "Măm... ủa xương?" };
            return l;
        }
    }
}
