#import <Cocoa/Cocoa.h>
#import <FlutterMacOS/FlutterMacOS.h>
#import "SqflitePluginPublic.h"

@interface DayDelegate : FlutterAppDelegate
@property(strong) NSWindow *window;
@property(strong) FlutterMethodChannel *commands;
@end
@implementation DayDelegate
- (void)taskAction:(NSMenuItem *)sender {
    [self.commands invokeMethod:sender.representedObject arguments:nil];
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender { return YES; }
- (BOOL)applicationSupportsSecureRestorableState:(NSApplication *)app { return YES; }
@end

static NSMenu *submenu(NSString *title) {
  NSMenuItem *item = [NSApp.mainMenu addItemWithTitle:title action:nil keyEquivalent:@""];
  item.submenu = [[NSMenu alloc] initWithTitle:title];
  return item.submenu;
}

int main(int argc, const char *argv[]) {
  @autoreleasepool {
    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    app.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    DayDelegate *delegate = [DayDelegate new];
    app.delegate = delegate;
    app.mainMenu = [NSMenu new];
    NSMenu *day = submenu(@"Мой день");
    delegate.applicationMenu = day;
    [day addItemWithTitle:@"О программе «Мой день»" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    [day addItem:[NSMenuItem separatorItem]];
    [day addItemWithTitle:@"Скрыть" action:@selector(hide:) keyEquivalent:@"h"];
    [day addItemWithTitle:@"Завершить «Мой день»" action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu *tasks = submenu(@"Задачи");
    for (NSArray *spec in @[@[@"Новая задача", @"n", @"new"], @[@"Сохранить задачу", @"s", @"save"], @[@"Поиск", @"f", @"find"]]) {
        NSMenuItem *item = [tasks addItemWithTitle:spec[0] action:@selector(taskAction:) keyEquivalent:spec[1]];
        item.target = delegate;
        item.representedObject = spec[2];
    }
    NSMenu *edit = submenu(@"Правка");
    [edit addItemWithTitle:@"Отменить" action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@"Повторить" action:@selector(redo:) keyEquivalent:@"Z"];
    [edit addItem:[NSMenuItem separatorItem]];
    [edit addItemWithTitle:@"Вырезать" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Скопировать" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Вставить" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Выбрать всё" action:@selector(selectAll:) keyEquivalent:@"a"];
    NSMenu *windowMenu = submenu(@"Окно");
    app.windowsMenu = windowMenu;
    [windowMenu addItemWithTitle:@"Свернуть" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [windowMenu addItemWithTitle:@"Закрыть" action:@selector(performClose:) keyEquivalent:@"w"];
    NSRect screen = NSScreen.mainScreen.visibleFrame;
    NSRect frame = NSMakeRect(0,0,MIN(1180,screen.size.width-40),MIN(780,screen.size.height-60));
    NSWindow *win = [[NSWindow alloc] initWithContentRect:frame
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable|NSWindowStyleMaskMiniaturizable
        backing:NSBackingStoreBuffered defer:NO];
    delegate.window = win;
    delegate.mainFlutterWindow = win;
    win.releasedWhenClosed = NO;
    win.title = @"Мой день";
    win.contentMinSize = NSMakeSize(720,480);
    FlutterViewController *vc = [[FlutterViewController alloc] initWithProject:nil];
    win.contentViewController = vc;
    delegate.commands = [FlutterMethodChannel methodChannelWithName:@"myday/commands" binaryMessenger:vc.engine.binaryMessenger];
    [SqflitePlugin registerWithRegistrar:[vc registrarForPlugin:@"SqflitePlugin"]];
    [win setContentSize:frame.size];
    [win center];
    [win setFrameAutosaveName:@"MyDayWindow"];
    [win makeKeyAndOrderFront:nil];
    [app activateIgnoringOtherApps:YES];
    [app run];
  }
  return 0;
}
