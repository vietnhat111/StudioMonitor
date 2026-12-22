#include "NVMeSMART.h"

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/storage/nvme/NVMeSMARTLibExternal.h>
#include <string.h>

_Static_assert(sizeof(NVMeSMARTData) == 512, "Nhat ky SMART phai dung 512 byte");

IOReturn SMReadNVMeSMART(io_service_t service, unsigned char *out) {
    IOCFPlugInInterface **plugin = NULL;
    IONVMeSMARTInterface **smart = NULL;
    SInt32 score = 0;

    IOReturn result = IOCreatePlugInInterfaceForService(service, kIONVMeSMARTUserClientTypeID,
                                                        kIOCFPlugInInterfaceID, &plugin, &score);
    if (result != kIOReturnSuccess || plugin == NULL) {
        return result != kIOReturnSuccess ? result : kIOReturnError;
    }

    HRESULT found = (*plugin)->QueryInterface(plugin, CFUUIDGetUUIDBytes(kIONVMeSMARTInterfaceID), (LPVOID *)&smart);
    if (found == S_OK && smart != NULL) {
        NVMeSMARTData data;
        memset(&data, 0, sizeof(data));
        result = (*smart)->SMARTReadData(smart, &data);
        if (result == kIOReturnSuccess) { memcpy(out, &data, sizeof(data)); }
        (*smart)->Release(smart);
    } else {
        result = kIOReturnUnsupported;
    }
    IODestroyPlugInInterface(plugin);
    return result;
}
