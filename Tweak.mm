#import <Foundation/Foundation.h>
#import "ModMenu.h"

__attribute__((constructor)) static void MMEntry(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [ModMenu installWhenReady];
    });
}
