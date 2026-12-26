#import <Foundation/Foundation.h>

// Glass look for Threads' own tab bar and floating + button on iOS 18 and earlier, where Threads
// draws them as solid blocks. iOS 26 has its own glass, so nothing is hooked there.
// Keep Tab Bar Visible for that older bar is here too: both switches change the same two views.
#ifdef __cplusplus
extern "C" {
#endif

BOOL TPGlassSupported(void);   // NO on iOS 26 and newer
void TPGlassReload(void);      // applies both switches (TPKeyGlass, TPKeyPinTabBar) to what is on screen

#ifdef __cplusplus
}
#endif
