#import <Foundation/Foundation.h>

@interface ModMenu : NSObject
+ (void)installWhenReady;   // waits for the game window, installs game hooks + the 3-finger triple-tap
@end
