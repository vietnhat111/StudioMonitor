#ifndef NVME_SMART_H
#define NVME_SMART_H

#include <IOKit/IOKitLib.h>

/// Đọc nhật ký SMART/Health (512 byte) của ổ NVMe. Chỉ đọc, không ghi gì vào ổ.
/// `out` phải đủ 512 byte. Trả kIOReturnSuccess khi đọc được.
IOReturn SMReadNVMeSMART(io_service_t service, unsigned char *out);

#endif
