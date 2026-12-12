#import <AppKit/AppKit.h>

// Only GUI apps in this user's workspace. Do not terminate a terminal or an
// active command merely because it uses the same executable name as the app.
int clientState(const char *name, int stop) {
    @autoreleasepool {
        NSString *app = [[NSString stringWithUTF8String:name] stringByAppendingString:@".app"];
        int running = 0;
        for (NSRunningApplication *item in NSWorkspace.sharedWorkspace.runningApplications) {
            if (item.bundleURL && [item.bundleURL.lastPathComponent caseInsensitiveCompare:app] == NSOrderedSame && !item.terminated) {
                running = 1;
                if (stop) [item terminate];
            }
        }
        return running;
    }
}
