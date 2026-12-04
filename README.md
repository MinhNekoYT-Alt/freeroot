# Freeroot

Trình chạy Ubuntu trong môi trường người dùng bằng Proot. Khi chạy `freeroot.sh`, bạn chọn Ubuntu 22.04 LTS hoặc Ubuntu 24.04 LTS; root filesystem của từng phiên bản được lưu riêng nên có thể giữ cả hai.

## Yêu cầu

- Linux hoặc Android/Termux có Bash, `curl`, `tar` và kết nối Internet.
- Kiến trúc `x86_64` hoặc `aarch64`.
- Đủ dung lượng trống để tải và giải nén Ubuntu Base.

## Chạy

```sh
chmod +x freeroot.sh
./freeroot.sh
```

Chọn `1` để chạy Ubuntu 22.04 hoặc `2` để chạy Ubuntu 24.04. Lần đầu, script tải Ubuntu Base chính thức và cài vào `ubuntu-22.04/` hoặc `ubuntu-24.04/`. Những lần tiếp theo, root filesystem đã cài sẽ được dùng lại.

Để vào lại môi trường, chạy `freeroot.sh` và chọn đúng phiên bản. Thoát shell Ubuntu bằng lệnh `exit`. Để cài mới một phiên bản, trước tiên sao lưu dữ liệu rồi xóa đúng thư mục `ubuntu-22.04/` hoặc `ubuntu-24.04/` tương ứng.

## Cấu trúc chính

```text
freeroot.sh
proot-x86_64
proot-aarch64
```

Các file `proot-*` là binary dựng sẵn lấy từ [Mytai20100/freeroot](https://github.com/Mytai20100/freeroot). Ý tưởng và cách chạy dựa trên [foxytouxxx/freeroot](https://github.com/foxytouxxx/freeroot) và repo của Mytai20100. Vui lòng xem các giấy phép và ghi nhận tác giả trong `LICENSE` và repo nguồn trước khi phân phối lại.

## Ghi chú

Proot mô phỏng quyền root trong không gian người dùng; nó không cấp quyền root của hệ điều hành máy chủ. Môi trường này phù hợp cho học tập và thử nghiệm. Tránh lưu dữ liệu quan trọng duy nhất trong root filesystem.
