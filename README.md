# duckstation-alpine

## CHANGED FILES:

### src/duckstation-qt/autoupdaterdialog.cpp:
prevent AppImage components from loading. 

### src/common/threading.cpp:
'sem_clockwait' is not available on musl,
but 'sem_trywait' is, thus we wait for a semaphore to be available
caveat: possible 1ms delay between checks.

### src/common/threading.h:
modified mutex size for aarch64 from 48 bytes to 40, 
so it could work on musl-libc.

### src/util/page_fault_handler.cpp:
fixes a musl compatibility issue in the page-fault handler,
by using the reserved context field’s native byte-pointer type.

**NOTE: AI WAS USED FOR SOME PATCHES.**

**i have spend DAYS getting this to work as intended, and all of the code in this repo, (except for the patches), is hand-written.**

** my stance on AI didn't change, i do not like it, but it can be helpful when debugging.**

** keep in mind: it is not about AI itself, but about who uses it, and what their intentions are.**

**Cheers, ConzZah.**
