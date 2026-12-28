// The AppKit calls findanyfile needs beyond pkg/ui: Trash, Finder reveal, menus, the open panel,
// Quick Look, appearance.
#import <AppKit/AppKit.h>
#import <Quartz/Quartz.h>

static NSURL *url_for(const char *path) {
    // isDirectory:NO keeps a symlink to a folder from gaining a trailing slash, which would follow it.
    NSString *s = path ? [NSFileManager.defaultManager stringWithFileSystemRepresentation:path length:strlen(path)] : nil;
    return s.length ? [NSURL fileURLWithPath:s isDirectory:NO] : nil;
}

// 0 on success; otherwise 1 with a UTF-8 message in `err`.
int32_t faf_trash(const char *path, char *err, size_t cap) {
    @autoreleasepool {
        NSURL *url = url_for(path);
        NSError *e = nil;
        if (url && [NSFileManager.defaultManager trashItemAtURL:url resultingItemURL:nil error:&e]) return 0;
        NSString *why = e.localizedFailureReason ?: e.localizedDescription ?: @"The path could not be read.";
        NSError *under = e.userInfo[NSUnderlyingErrorKey];
        if (under) why = [why stringByAppendingFormat:@" (%@ %ld)", under.domain, (long)under.code];
        if (cap) strlcpy(err, why.UTF8String, cap);
        return 1;
    }
}

void faf_reveal(const char *path) {
    @autoreleasepool {
        NSURL *url = url_for(path);
        if (url) [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[url]];
    }
}

void faf_open_privacy_settings(void) {
    @autoreleasepool {
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:
            @"x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"]];
    }
}

int32_t faf_is_dark(void) {
    @autoreleasepool {
        return [[NSUserDefaults.standardUserDefaults stringForKey:@"AppleInterfaceStyle"] isEqualToString:@"Dark"];
    }
}

@interface FafMenuTarget : NSObject
@property (nonatomic) NSInteger picked;
@end
@implementation FafMenuTarget
- (void)pick:(NSMenuItem *)item { self.picked = item.tag; }
@end

// A popup menu at `x`, `y` from the content's top left. `labels` has a line per entry: "-" for a
// separator, else a space or "!" (disabled) and the title. Returns the line chosen, or -1.
int32_t faf_menu(const char *labels, int32_t checked, double x, double y) {
    @autoreleasepool {
        NSView *view = (NSApp.keyWindow ?: NSApp.mainWindow).contentView;
        if (!view) return -1;
        FafMenuTarget *target = [FafMenuTarget new];
        target.picked = -1;
        NSMenu *menu = [NSMenu new];
        menu.autoenablesItems = NO;
        NSInteger tag = 0;
        for (NSString *line in [@(labels) componentsSeparatedByString:@"\n"]) {
            if ([line isEqualToString:@"-"]) {
                [menu addItem:NSMenuItem.separatorItem];
            } else {
                NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:[line substringFromIndex:1] action:@selector(pick:) keyEquivalent:@""];
                item.target = target;
                item.tag = tag;
                item.enabled = ![line hasPrefix:@"!"];
                item.state = tag == checked ? NSControlStateValueOn : NSControlStateValueOff;
                [menu addItem:item];
            }
            tag++;
        }
        NSPoint at = NSMakePoint(x, view.isFlipped ? y : NSHeight(view.bounds) - y);
        [menu popUpMenuPositioningItem:nil atLocation:at inView:view];
        return (int32_t)target.picked;
    }
}

// 1 with the chosen file's path in `out`, 0 when the panel was cancelled.
int32_t faf_choose_file(char *out, size_t cap) {
    @autoreleasepool {
        NSOpenPanel *panel = NSOpenPanel.openPanel;
        panel.message = @"Choose the script to run on each item.";
        if ([panel runModal] != NSModalResponseOK || !panel.URL) return 0;
        return strlcpy(out, panel.URL.fileSystemRepresentation, cap) < cap;
    }
}

@interface FafPreview : NSObject <QLPreviewPanelDataSource, QLPreviewPanelDelegate>
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, weak) NSWindow *owner;
@end

@implementation FafPreview
- (NSInteger)numberOfPreviewItemsInPreviewPanel:(QLPreviewPanel *)panel {
    (void)panel;
    return self.url ? 1 : 0;
}
- (id<QLPreviewItem>)previewPanel:(QLPreviewPanel *)panel previewItemAtIndex:(NSInteger)index {
    (void)panel; (void)index;
    return self.url;
}
// The panel is the key window while it is open: hand its keys to the app window's event queue, so
// the arrows keep moving the selection and Space reaches the same toggle.
- (BOOL)previewPanel:(QLPreviewPanel *)panel handleEvent:(NSEvent *)event {
    (void)panel;
    if ((event.type != NSEventTypeKeyDown && event.type != NSEventTypeKeyUp) || !self.owner) return NO;
    // 123...126 arrows, 49 space.
    if (event.keyCode != 49 && (event.keyCode < 123 || event.keyCode > 126)) return NO;
    NSEvent *copy = [NSEvent keyEventWithType:event.type location:NSZeroPoint modifierFlags:event.modifierFlags
        timestamp:event.timestamp windowNumber:self.owner.windowNumber context:nil characters:event.characters
        charactersIgnoringModifiers:event.charactersIgnoringModifiers isARepeat:event.isARepeat keyCode:event.keyCode];
    [NSApp postEvent:copy atStart:NO];
    return YES;
}
@end

static FafPreview *g_preview;

int32_t faf_preview_visible(void);

// The panel finds its controller by walking the responder chain, which ends at NSApp.
@interface NSApplication (FafPreview)
@end
@implementation NSApplication (FafPreview)
- (BOOL)acceptsPreviewPanelControl:(QLPreviewPanel *)panel { (void)panel; return g_preview != nil; }
- (void)beginPreviewPanelControl:(QLPreviewPanel *)panel { panel.dataSource = g_preview; panel.delegate = g_preview; }
- (void)endPreviewPanelControl:(QLPreviewPanel *)panel {
    panel.dataSource = nil;
    panel.delegate = nil;
    // However the panel closed, the keyboard goes back to the results.
    dispatch_async(dispatch_get_main_queue(), ^{ if (!faf_preview_visible()) [g_preview.owner makeKeyWindow]; });
}
@end

int32_t faf_preview_visible(void) {
    return [QLPreviewPanel sharedPreviewPanelExists] && [QLPreviewPanel sharedPreviewPanel].isVisible;
}

// Points an open panel at `path`; an empty path closes it.
void faf_preview_update(const char *path) {
    if (!faf_preview_visible()) return;
    @autoreleasepool {
        QLPreviewPanel *panel = [QLPreviewPanel sharedPreviewPanel];
        g_preview.url = url_for(path);
        if (g_preview.url) [panel reloadData]; else [panel orderOut:nil];
    }
}

void faf_preview_toggle(const char *path) {
    @autoreleasepool {
        if (faf_preview_visible()) { [[QLPreviewPanel sharedPreviewPanel] orderOut:nil]; return; }
        if (!g_preview) g_preview = [FafPreview new];
        g_preview.owner = NSApp.mainWindow ?: NSApp.keyWindow;
        g_preview.url = url_for(path);
        if (g_preview.url && g_preview.owner) [[QLPreviewPanel sharedPreviewPanel] makeKeyAndOrderFront:nil];
    }
}
