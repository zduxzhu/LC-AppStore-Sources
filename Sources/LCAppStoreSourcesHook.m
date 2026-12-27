#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

typedef UIViewController * _Nonnull (^LCSourceViewControllerBuilder)(void);
typedef void (*LCRegisterTabBarItemIMP)(
    id,
    SEL,
    LCSourceViewControllerBuilder,
    NSString *,
    NSString *,
    NSString *
);

static LCRegisterTabBarItemIMP originalRegisterTabBarItem = NULL;

@interface LCASHookProbeViewController : UIViewController
@end

@implementation LCASHookProbeViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.title = @"Sources";

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *icon = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"books.vertical.fill"]];
    icon.tintColor = [UIColor systemBlueColor];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [icon.heightAnchor constraintEqualToConstant:42].active = YES;
    [icon.widthAnchor constraintEqualToConstant:42].active = YES;

    UILabel *title = [[UILabel alloc] init];
    title.text = @"LC AppStore Sources";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
    title.textColor = [UIColor labelColor];

    UILabel *detail = [[UILabel alloc] init];
    detail.text = @"Hook interception is active";
    detail.font = [UIFont preferredFontForTextStyle:UIFontTextStyle subheadline];
    detail.textColor = [UIColor secondaryLabelColor];

    [stack addArrangedSubview:icon];
    [stack addArrangedSubview:title];
    [stack addArrangedSubview:detail];
    [self.view addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor]
    ]];
}

@end

static void hookedRegisterTabBarItem(
    id self,
    SEL _cmd,
    LCSourceViewControllerBuilder builder,
    NSString *tag,
    NSString *tabBarText,
    NSString *tabBarSystemImage
) {
    if ([tag isEqualToString:@"sources"]) {
        NSLog(@"[LC-AppStore-Sources] intercepted Sources tab registration; original builder=%@",
              builder ? @"present" : @"nil");

        LCSourceViewControllerBuilder replacement = ^UIViewController *{
            NSLog(@"[LC-AppStore-Sources] replacement Sources controller created");
            return [LCASHookProbeViewController new];
        };

        originalRegisterTabBarItem(self, _cmd, replacement, tag, tabBarText, tabBarSystemImage);
        return;
    }

    originalRegisterTabBarItem(self, _cmd, builder, tag, tabBarText, tabBarSystemImage);
}

__attribute__((constructor))
static void LCAppStoreSourcesInstallHook(void) {
    @autoreleasepool {
        Class helperClass = objc_getClass("LCUITweakHelper");
        if (!helperClass) {
            NSLog(@"[LC-AppStore-Sources] ERROR: LCUITweakHelper class not found");
            return;
        }

        SEL selector = NSSelectorFromString(
            @"registerTabBarItem:tag:tabBarText:tabBarSystemImage:"
        );
        Method method = class_getClassMethod(helperClass, selector);
        if (!method) {
            NSLog(@"[LC-AppStore-Sources] ERROR: registration selector not found");
            return;
        }

        IMP previous = method_getImplementation(method);
        originalRegisterTabBarItem = (LCRegisterTabBarItemIMP)previous;
        method_setImplementation(method, (IMP)hookedRegisterTabBarItem);

        NSLog(@"[LC-AppStore-Sources] Hook installed for LCUITweakHelper Sources registration");
    }
}
