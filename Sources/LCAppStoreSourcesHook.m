#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <CommonCrypto/CommonDigest.h>
#import <ImageIO/ImageIO.h>

typedef UIViewController * _Nonnull (^LCSourceViewControllerBuilder)(void);
typedef void (*LCRegisterTabBarItemIMP)(id, SEL, LCSourceViewControllerBuilder, NSString *, NSString *, NSString *);

static LCRegisterTabBarItemIMP originalRegisterTabBarItem = NULL;
static NSString * const LCASDefaultsKey = @"LCAltStoreSourceURLs";
static NSString * const LCASCacheDirectory = @"AltStoreSourceCache";
static NSString * const LCASSourceDataDidChangeNotification = @"LCASSourceDataDidChangeNotification";

@interface LCASSourceCard : UIControl
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *metaLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, copy) NSString *sourceURL;
@property (nonatomic, assign) BOOL suppressNextTap;
@property (nonatomic, assign) CGPoint touchStartPoint;
@end

@implementation LCASSourceCard
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    self.suppressNextTap = NO;
    UITouch *touch = touches.anyObject;
    self.touchStartPoint = touch ? [touch locationInView:self] : CGPointZero;
    [super touchesBegan:touches withEvent:event];
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = touches.anyObject;
    if (touch) {
        CGPoint point = [touch locationInView:self];
        if (hypot(point.x - self.touchStartPoint.x, point.y - self.touchStartPoint.y) > 10.0) {
            self.suppressNextTap = YES;
        }
    }
    [super touchesMoved:touches withEvent:event];
}
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
        self.layer.cornerRadius = 18.0;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 0.5;
        self.layer.borderColor = [UIColor separatorColor].CGColor;

        _iconView = [UIImageView new];
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        _iconView.clipsToBounds = YES;
        _iconView.layer.cornerRadius = 13;
        _iconView.backgroundColor = [UIColor tertiarySystemFillColor];
        _iconView.image = [UIImage systemImageNamed:@"shippingbox"];
        _iconView.tintColor = [UIColor secondaryLabelColor];

        _nameLabel = [UILabel new];
        _nameLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        _nameLabel.textColor = UIColor.labelColor;
        _nameLabel.numberOfLines = 1;

        _subtitleLabel = [UILabel new];
        _subtitleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        _subtitleLabel.textColor = UIColor.secondaryLabelColor;
        _subtitleLabel.numberOfLines = 1;

        _metaLabel = [UILabel new];
        _metaLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
        _metaLabel.textColor = UIColor.tertiaryLabelColor;
        _metaLabel.numberOfLines = 1;

        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spinner.translatesAutoresizingMaskIntoConstraints = NO;
        _spinner.hidesWhenStopped = YES;

        UIStackView *labels = [[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel, _subtitleLabel, _metaLabel]];
        labels.axis = UILayoutConstraintAxisVertical;
        labels.spacing = 4;
        labels.translatesAutoresizingMaskIntoConstraints = NO;
        [labels setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_iconView, labels, _spinner]];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.alignment = UIStackViewAlignmentCenter;
        row.spacing = 12;
        row.translatesAutoresizingMaskIntoConstraints = NO;
        row.userInteractionEnabled = NO; // Let the parent UIControl receive taps across the full card.
        _spinner.userInteractionEnabled = NO;
        [self addSubview:row];

        [NSLayoutConstraint activateConstraints:@[
            [_iconView.widthAnchor constraintEqualToConstant:56],
            [_iconView.heightAnchor constraintEqualToConstant:56],
            [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [row.topAnchor constraintEqualToAnchor:self.topAnchor constant:14],
            [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14]
        ]];
        [labels setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    }
    return self;
}
@end

static NSString *LCASLanguageCode(void) {
    NSBundle *hostBundle = nil;
    SEL selector = NSSelectorFromString(@"lcMainBundle");
    if ([NSUserDefaults respondsToSelector:selector]) hostBundle = ((id (*)(id, SEL))objc_msgSend)(NSUserDefaults.class, selector);
    if (!hostBundle) hostBundle = NSBundle.mainBundle;
    NSString *language = hostBundle.preferredLocalizations.firstObject ?: @"en";
    return [language.lowercaseString hasPrefix:@"zh"] ? @"zh" : @"en";
}
static NSString *LCASL(NSString *key) {
    static NSDictionary *strings;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        strings = @{
            @"en": @{@"Sources":@"Sources", @"YourSources":@"Your Sources", @"Intro":@"Discover and manage apps from your trusted sources.", @"Search":@"Search apps, developers, or bundle IDs", @"NoSources":@"No Sources Yet", @"AddHint":@"Tap + to add an AltStore source.", @"Apps":@"Apps", @"AddSource":@"Add Source", @"AddMessage":@"Enter an AltStore source URL.", @"Cancel":@"Cancel", @"Add":@"Add", @"Update":@"Update", @"Delete":@"Delete", @"RemoveSource":@"Remove Source", @"ConfirmDelete":@"Remove Source?", @"DeleteMessage":@"This source will be removed from your library.", @"Remove":@"Remove", @"Manage":@"Manage Source", @"NoResults":@"No apps or sources found", @"NoApps":@"This source does not contain any apps.", @"App":@"App", @"VersionUnavailable":@"Version unavailable", @"About":@"About This App", @"Screenshots":@"Screenshots", @"Get":@"GET", @"Unavailable":@"Unavailable", @"InvalidDownload":@"This app does not provide a valid download URL.", @"OK":@"OK", @"Beta":@"BETA", @"LocalSource":@"Local source", @"AppsSection":@"Apps  ·  %lu", @"AppCount":@"%lu apps", @"Size":@"Size", @"Category":@"Category", @"What'sNew":@"What's New", @"Source":@"Source", @"AppUpdates":@"App Updates", @"AppUpdatesHint":@"Updates available for your installed apps", @"AllApps":@"All Apps", @"AllAppsHint":@"Browse every app from your sources", @"AllAppsCount":@"%lu apps", @"SortName":@"Name", @"SortUpdated":@"Recently Updated", @"DownloadIPA":@"Download IPA", @"Updated":@"Updated", @"OlderVersions":@"Previous Versions", @"InstallVersion":@"Install", @"NoPreviousVersions":@"No previous versions are available.", @"Downloading":@"Preparing IPA…", @"NoUpdates":@"All your installed apps are up to date.", @"Recommended":@"Recommended Sources", @"RecommendedHint":@"Curated third-party sources · URLs and JSON are checked before adding", @"SearchSources":@"Search source name or URL", @"Checking":@"Checking…", @"Added":@"Added", @"AddRecommended":@"Add", @"SourceCheckTitle":@"Source Validation", @"InvalidSourceURL":@"Invalid source URL. Nothing was added.", @"NetworkFailure":@"Network request failed", @"InvalidResponse":@"Invalid server response", @"EmptyOrLargeSource":@"Source file is empty or exceeds 20 MB", @"InvalidSourceJSON":@"JSON does not match the AltStore source format", @"SourceAdded":@"Source validated and added to Your Sources.", @"ValidationFailed":@"Validation failed. Nothing was added.", @"UnknownError":@"Unknown error", @"AppTestersSubtitle":@"Apps and useful utilities", @"OwOSubtitle":@"Apps and plugins", @"DriftySubtitle":@"Modified apps and utilities", @"TTJBSubtitle":@"General app library"},
            @"zh": @{@"Sources":@"源", @"YourSources":@"我的源", @"Intro":@"浏览并管理来自可信源的应用。", @"Search":@"搜索应用、开发者或 Bundle ID", @"NoSources":@"还没有添加源", @"AddHint":@"点击右上角 + 添加 AltStore 源。", @"Apps":@"应用", @"AddSource":@"添加源", @"AddMessage":@"输入 AltStore 源地址。", @"Cancel":@"取消", @"Add":@"添加", @"Update":@"更新", @"Delete":@"删除", @"RemoveSource":@"删除源", @"ConfirmDelete":@"确定删除此源？", @"DeleteMessage":@"此源将从你的源列表中移除。", @"Remove":@"删除", @"Manage":@"管理源", @"NoResults":@"没有找到匹配的应用或源", @"NoApps":@"此源暂时没有提供应用。", @"App":@"应用", @"VersionUnavailable":@"版本信息不可用", @"About":@"应用介绍", @"Screenshots":@"截图", @"Get":@"获取", @"Unavailable":@"暂不可用", @"InvalidDownload":@"此应用没有提供有效的下载地址。", @"OK":@"好", @"Beta":@"测试版", @"LocalSource":@"本地源", @"AppsSection":@"应用  ·  %lu", @"AppCount":@"%lu 个应用", @"Size":@"大小", @"Category":@"分类", @"What'sNew":@"更新内容", @"Source":@"所属源", @"AppUpdates":@"应用更新", @"AppUpdatesHint":@"查看已安装应用可用的更新", @"AllApps":@"所有应用", @"AllAppsHint":@"浏览所有已添加源中的应用", @"AllAppsCount":@"%lu 个应用", @"SortName":@"按名称", @"SortUpdated":@"按更新时间", @"DownloadIPA":@"下载 IPA", @"Updated":@"更新时间", @"OlderVersions":@"历史版本", @"InstallVersion":@"安装", @"NoPreviousVersions":@"暂无可用的历史版本。", @"Downloading":@"正在准备 IPA…", @"NoUpdates":@"所有已安装应用均为最新版本。", @"Recommended":@"推荐源", @"RecommendedHint":@"精选第三方源 · 添加前自动检查链接和 JSON 格式", @"SearchSources":@"搜索源名称或链接", @"Checking":@"检查中…", @"Added":@"已添加", @"AddRecommended":@"添加", @"SourceCheckTitle":@"源链接检查", @"InvalidSourceURL":@"源地址格式无效，未添加。", @"NetworkFailure":@"网络请求失败", @"InvalidResponse":@"服务器响应无效", @"EmptyOrLargeSource":@"源文件为空或超过 20 MB", @"InvalidSourceJSON":@"JSON 不符合 AltStore 源格式", @"SourceAdded":@"源验证成功，已添加到「我的源」。", @"ValidationFailed":@"验证失败，未添加。", @"UnknownError":@"未知错误", @"AppTestersSubtitle":@"综合应用与实用工具", @"OwOSubtitle":@"应用与插件合集", @"DriftySubtitle":@"修改版应用与工具", @"TTJBSubtitle":@"综合应用库"}
        };
    });
    NSString *lang = LCASLanguageCode();
    return strings[lang][key] ?: strings[@"en"][key] ?: key;
}

// Source JSON is external input: normalize nullable JSON values before UIKit sees them.
static NSString *LCASString(id value) {
    return [value isKindOfClass:NSString.class] ? (NSString *)value : nil;
}
static NSDictionary *LCASLatestVersion(NSDictionary *app) {
    if (![app isKindOfClass:NSDictionary.class]) return @{};
    id versions = app[@"versions"];
    if ([versions isKindOfClass:NSArray.class] && [versions count] > 0) {
        id first = [versions firstObject];
        if ([first isKindOfClass:NSDictionary.class]) return first;
    }
    return app;
}

static NSDate *LCASVersionDate(NSDictionary *version) {
    NSString *raw = LCASString(version[@"date"]) ?: LCASString(version[@"releaseDate"]) ?: LCASString(version[@"updatedDate"]);
    if (!raw.length) return nil;
    NSISO8601DateFormatter *formatter = [NSISO8601DateFormatter new];
    formatter.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
    NSDate *date = [formatter dateFromString:raw];
    if (!date) { formatter.formatOptions = NSISO8601DateFormatWithInternetDateTime; date = [formatter dateFromString:raw]; }
    if (!date) {
        NSDateFormatter *fallback = [NSDateFormatter new];
        fallback.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        fallback.dateFormat = @"yyyy-MM-dd";
        date = [fallback dateFromString:raw];
    }
    return date;
}
static NSString *LCASFormattedVersionDate(NSDictionary *version) {
    NSDate *date = LCASVersionDate(version);
    if (!date) return nil;
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale currentLocale];
    formatter.dateStyle = NSDateFormatterMediumStyle;
    formatter.timeStyle = NSDateFormatterNoStyle;
    return [formatter stringFromDate:date];
}
static void LCASBeginIPAInstall(NSURL *downloadURL) {
    if (!downloadURL) return;
    Class helper = objc_getClass(@"LCUITweakHelper");
    SEL selectTab = NSSelectorFromString(@"selectTab:");
    if (helper && [helper respondsToSelector:selectTab]) ((BOOL (*)(id, SEL, id))objc_msgSend)(helper, selectTab, @"apps");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"InstallAppNotification" object:@{@"url":downloadURL}];
    });
}

static BOOL LCASIsWebURL(NSURL *url) {
    NSString *scheme = url.scheme.lowercaseString;
    return url && url.host.length && ([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"]);
}
static NSURL *LCASResolveURL(NSString *value, NSString *base) {
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *trimmed = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) return nil;
    NSURL *candidate = [NSURL URLWithString:trimmed];
    if (!candidate.scheme.length && base.length) {
        NSURL *baseURL = [NSURL URLWithString:base];
        if (!LCASIsWebURL(baseURL)) return nil;
        candidate = [NSURL URLWithString:trimmed relativeToURL:baseURL].absoluteURL;
    }
    return LCASIsWebURL(candidate) ? candidate : nil;
}

static char LCASImageURLAssociationKey;
static char LCASSwipeStartOffsetAssociationKey;
static NSCache<NSString *, UIImage *> *LCASImageCache(void) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ cache = [NSCache new]; cache.countLimit = 300; });
    return cache;
}
static void LCASLoadImage(UIImageView *view, NSString *value, NSString *base, NSString *placeholderSymbol) {
    if (![view isKindOfClass:UIImageView.class]) return;
    NSURL *url = LCASResolveURL(value, base);
    NSString *key = url.absoluteString;
    objc_setAssociatedObject(view, &LCASImageURLAssociationKey, key, OBJC_ASSOCIATION_COPY_NONATOMIC);

    view.image = [UIImage systemImageNamed:placeholderSymbol ?: @"app.dashed"];
    view.contentMode = UIViewContentModeScaleAspectFit;
    view.tintColor = UIColor.secondaryLabelColor;
    if (!url) return;

    UIImage *cached = [LCASImageCache() objectForKey:key];
    if (cached) {
        view.image = cached;
        view.contentMode = UIViewContentModeScaleAspectFill;
        return;
    }

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
        cachePolicy:NSURLRequestReturnCacheDataElseLoad timeoutInterval:20.0];
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error || ![response isKindOfClass:NSHTTPURLResponse.class]) return;
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        NSString *mime = http.MIMEType.lowercaseString;
        if (http.statusCode < 200 || http.statusCode >= 300 ||
            ![mime hasPrefix:@"image/"] || data.length == 0 || data.length > 12 * 1024 * 1024) return;

        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
        if (!source) return;
        NSDictionary *options = @{
            (NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
            (NSString *)kCGImageSourceThumbnailMaxPixelSize: @1200,
            (NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES
        };
        CGImageRef thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
        CFRelease(source);
        if (!thumbnail) return;
        UIImage *image = [UIImage imageWithCGImage:thumbnail];
        CGImageRelease(thumbnail);
        if (!image) return;

        [LCASImageCache() setObject:image forKey:key];
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *currentKey = objc_getAssociatedObject(view, &LCASImageURLAssociationKey);
            if ([currentKey isEqualToString:key]) {
                view.image = image;
                view.contentMode = UIViewContentModeScaleAspectFill;
            }
        });
    }];
    [task resume];
}


@interface LCASAppDetailButton : UIButton
@property (nonatomic, assign) CGPoint trackingOrigin;
@property (nonatomic, assign) BOOL cancelledByMovement;
@end
@interface LCASAppDetailViewController : UIViewController
@property (nonatomic, copy) NSDictionary *app;
@property (nonatomic, copy) NSString *sourceURL;
@property (nonatomic, assign) BOOL isUpdate;
@end

@implementation LCASAppDetailViewController
- (UILabel *)label:(NSString *)text style:(UIFontTextStyle)style color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = LCASString(text) ?: @"";
    label.font = [UIFont preferredFontForTextStyle:style];
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    if (![self.app isKindOfClass:NSDictionary.class]) self.app = @{};
    self.title = LCASString(self.app[@"name"]) ?: LCASL(@"App");
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.directionalLockEnabled = YES;
    scroll.alwaysBounceHorizontal = NO;
    scroll.showsHorizontalScrollIndicator = NO;
    [self.view addSubview:scroll];
    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-20],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:24],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-32],
        [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-40]
    ]];
    UIStackView *hero = [[UIStackView alloc] initWithArrangedSubviews:@[]];
    hero.axis = UILayoutConstraintAxisHorizontal;
    hero.alignment = UIStackViewAlignmentCenter;
    hero.spacing = 16;
    UIImageView *icon = [UIImageView new];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.contentMode = UIViewContentModeScaleAspectFill;
    icon.clipsToBounds = YES;
    icon.layer.cornerRadius = 20;
    icon.backgroundColor = UIColor.tertiarySystemFillColor;
    [icon.widthAnchor constraintEqualToConstant:88].active = YES;
    [icon.heightAnchor constraintEqualToConstant:88].active = YES;
    [hero addArrangedSubview:icon];
    UIStackView *titles = [UIStackView new];
    titles.axis = UILayoutConstraintAxisVertical;
    titles.spacing = 5;
    [titles addArrangedSubview:[self label:LCASString(self.app[@"name"]) style:UIFontTextStyleTitle2 color:UIColor.labelColor]];
    [titles addArrangedSubview:[self label:LCASString(self.app[@"developerName"]) ?: LCASString(self.app[@"bundleIdentifier"]) ?: @"" style:UIFontTextStyleSubheadline color:UIColor.secondaryLabelColor]];
    [hero addArrangedSubview:titles];

    // Keep GET beside the app identity at the top of the detail page,
    // rather than pinning it to the bottom edge of the screen.
    LCASAppDetailButton *install = [LCASAppDetailButton buttonWithType:UIButtonTypeSystem];
    [install setTitle:LCASL(self.isUpdate ? @"Update" : @"Get") forState:UIControlStateNormal];
    install.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [install setTitleColor:UIColor.systemBlueColor forState:UIControlStateNormal];
    install.backgroundColor = UIColor.tertiarySystemFillColor;
    install.layer.cornerRadius = 15;
    install.accessibilityLabel = [NSString stringWithFormat:@"%@ %@", LCASL(self.isUpdate ? @"Update" : @"Get"), LCASString(self.app[@"name"]) ?: @""];
    install.contentEdgeInsets = UIEdgeInsetsMake(7, 16, 7, 16);
    [install.widthAnchor constraintEqualToConstant:62].active = YES;
    [install.heightAnchor constraintEqualToConstant:34].active = YES;
    [install addTarget:self action:@selector(installApp) forControlEvents:UIControlEventTouchUpInside];
    [hero addArrangedSubview:install];

    [stack addArrangedSubview:hero];
    UIButton *download = [UIButton buttonWithType:UIButtonTypeSystem];
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *configuration = [UIButtonConfiguration grayButtonConfiguration];
        configuration.title = LCASL(@"DownloadIPA");
        configuration.image = [UIImage systemImageNamed:@"arrow.down.to.line"];
        configuration.imagePlacement = NSDirectionalRectEdgeLeading;
        configuration.imagePadding = 9.0;
        configuration.contentInsets = NSDirectionalEdgeInsetsMake(12, 16, 12, 16);
        configuration.cornerStyle = UIButtonConfigurationCornerStyleMedium;
        configuration.baseForegroundColor = UIColor.systemBlueColor;
        configuration.baseBackgroundColor = UIColor.tertiarySystemFillColor;
        download.configuration = configuration;
    } else {
        [download setTitle:LCASL(@"DownloadIPA") forState:UIControlStateNormal];
        [download setImage:[UIImage systemImageNamed:@"arrow.down.to.line"] forState:UIControlStateNormal];
        [download setTitleColor:UIColor.systemBlueColor forState:UIControlStateNormal];
        download.tintColor = UIColor.systemBlueColor;
        download.backgroundColor = UIColor.tertiarySystemFillColor;
        download.layer.cornerRadius = 12.0;
        download.contentEdgeInsets = UIEdgeInsetsMake(12, 16, 12, 16);
        download.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    }
    [download addTarget:self action:@selector(downloadLatestIPA) forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:download];
    LCASLoadImage(icon, LCASString(self.app[@"iconURL"]), self.sourceURL, @"app.fill");

    NSDictionary *latest = LCASLatestVersion(self.app);
    NSString *version = LCASString(latest[@"version"]) ?: LCASL(@"VersionUnavailable");
    NSString *bundle = LCASString(self.app[@"bundleIdentifier"]) ?: @"";
    NSString *meta = bundle.length ? [NSString stringWithFormat:@"%@  ·  %@", version, bundle] : version;
    [stack addArrangedSubview:[self label:meta style:UIFontTextStyleFootnote color:UIColor.secondaryLabelColor]];
    NSString *updatedDate = LCASFormattedVersionDate(latest);
    if (updatedDate.length) [stack addArrangedSubview:[self label:[NSString stringWithFormat:@"%@: %@", LCASL(@"Updated"), updatedDate] style:UIFontTextStyleFootnote color:UIColor.secondaryLabelColor]];
    NSMutableArray *facts = [NSMutableArray array];
    id sizeValue = latest[@"size"];
    if ([sizeValue respondsToSelector:@selector(longLongValue)] && [sizeValue longLongValue] > 0) {
        [facts addObject:[NSString stringWithFormat:@"%@: %.1f MB", LCASL(@"Size"), [sizeValue doubleValue] / 1048576.0]];
    }
    NSString *category = LCASString(self.app[@"category"]);
    if (category.length) [facts addObject:[NSString stringWithFormat:@"%@: %@", LCASL(@"Category"), category]];
    if (facts.count) [stack addArrangedSubview:[self label:[facts componentsJoinedByString:@"   ·   "] style:UIFontTextStyleFootnote color:UIColor.secondaryLabelColor]];
    if ([self.app[@"beta"] respondsToSelector:@selector(boolValue)] && [self.app[@"beta"] boolValue]) {
        UILabel *beta = [self label:LCASL(@"Beta") style:UIFontTextStyleCaption1 color:UIColor.systemOrangeColor];
        beta.font = [UIFont boldSystemFontOfSize:12];
        [stack addArrangedSubview:beta];
    }
    NSString *subtitle = LCASString(self.app[@"subtitle"]);
    if (subtitle.length) [stack addArrangedSubview:[self label:subtitle style:UIFontTextStyleHeadline color:UIColor.labelColor]];
    NSString *description = LCASString(self.app[@"localizedDescription"]) ?: LCASString(self.app[@"versionDescription"]);
    if (description.length) {
        [stack addArrangedSubview:[self label:LCASL(@"About") style:UIFontTextStyleTitle3 color:UIColor.labelColor]];
        [stack addArrangedSubview:[self label:description style:UIFontTextStyleBody color:UIColor.secondaryLabelColor]];
    }
    NSString *changelogText = LCASString(latest[@"versionDescription"]);
    if (changelogText.length) {
        [stack addArrangedSubview:[self label:LCASL(@"What'sNew") style:UIFontTextStyleTitle3 color:UIColor.labelColor]];
        [stack addArrangedSubview:[self label:changelogText style:UIFontTextStyleBody color:UIColor.secondaryLabelColor]];
    }
    if (self.sourceURL.length) {
        NSString *sourceName = [NSURL URLWithString:self.sourceURL].host ?: self.sourceURL;
        [stack addArrangedSubview:[self label:[NSString stringWithFormat:@"%@: %@", LCASL(@"Source"), sourceName] style:UIFontTextStyleFootnote color:UIColor.tertiaryLabelColor]];
    }
    NSArray *rawScreenshots = [self.app[@"screenshotURLs"] isKindOfClass:NSArray.class] ? self.app[@"screenshotURLs"] : @[];
    NSMutableArray<NSString *> *screenshots = [NSMutableArray array];
    for (id value in rawScreenshots) {
        if ([value isKindOfClass:NSString.class] && [screenshots count] < 12) [screenshots addObject:value];
    }
    if (screenshots.count) {
        [stack addArrangedSubview:[self label:LCASL(@"Screenshots") style:UIFontTextStyleTitle3 color:UIColor.labelColor]];
        UIScrollView *gallery = [UIScrollView new];
        gallery.showsHorizontalScrollIndicator = NO;
        UIStackView *images = [UIStackView new];
        images.axis = UILayoutConstraintAxisHorizontal;
        images.spacing = 10;
        for (NSString *url in screenshots) {
            UIImageView *shot = [UIImageView new];
            shot.frame = CGRectMake(0, 0, 210, 390);
            shot.translatesAutoresizingMaskIntoConstraints = NO;
            shot.contentMode = UIViewContentModeScaleAspectFill;
            shot.clipsToBounds = YES;
            shot.layer.cornerRadius = 14;
            shot.backgroundColor = UIColor.tertiarySystemFillColor;
            [shot.widthAnchor constraintEqualToConstant:210].active = YES;
            [shot.heightAnchor constraintEqualToConstant:390].active = YES;
            [images addArrangedSubview:shot];
            LCASLoadImage(shot, url, self.sourceURL, @"photo");
            shot.userInteractionEnabled = YES;
            UITapGestureRecognizer *shotTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openScreenshot:)];
            [shot addGestureRecognizer:shotTap];
            objc_setAssociatedObject(shotTap, @selector(openScreenshot:), url, OBJC_ASSOCIATION_COPY_NONATOMIC);
        }
        [gallery addSubview:images];
        images.translatesAutoresizingMaskIntoConstraints = NO;
        [NSLayoutConstraint activateConstraints:@[
            [images.leadingAnchor constraintEqualToAnchor:gallery.contentLayoutGuide.leadingAnchor],
            [images.trailingAnchor constraintEqualToAnchor:gallery.contentLayoutGuide.trailingAnchor],
            [images.topAnchor constraintEqualToAnchor:gallery.contentLayoutGuide.topAnchor],
            [images.bottomAnchor constraintEqualToAnchor:gallery.contentLayoutGuide.bottomAnchor],
            [images.heightAnchor constraintEqualToAnchor:gallery.frameLayoutGuide.heightAnchor]
        ]];
        [gallery.heightAnchor constraintEqualToConstant:390].active = YES;
        [stack addArrangedSubview:gallery];
    }

    NSArray *versions = [self.app[@"versions"] isKindOfClass:NSArray.class] ? self.app[@"versions"] : @[];
    if (versions.count > 1) {
        [stack addArrangedSubview:[self label:LCASL(@"OlderVersions") style:UIFontTextStyleTitle3 color:UIColor.labelColor]];
        for (NSUInteger index = 1; index < versions.count && index < 30; index++) {
            id raw = versions[index];
            if (![raw isKindOfClass:NSDictionary.class]) continue;
            NSDictionary *oldVersion = raw;
            NSString *oldName = LCASString(oldVersion[@"version"]) ?: @"?";
            NSString *oldDate = LCASFormattedVersionDate(oldVersion) ?: @"";
            UILabel *oldLabel = [self label:oldDate.length ? [NSString stringWithFormat:@"%@  ·  %@", oldName, oldDate] : oldName style:UIFontTextStyleSubheadline color:UIColor.labelColor];
            UIButton *installOld = [UIButton buttonWithType:UIButtonTypeSystem];
            [installOld setTitle:LCASL(@"InstallVersion") forState:UIControlStateNormal];
            installOld.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
            [installOld addTarget:self action:@selector(oldVersionTapped:) forControlEvents:UIControlEventTouchUpInside];
            objc_setAssociatedObject(installOld, @selector(oldVersionTapped:), oldVersion, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[oldLabel, installOld]];
            row.axis = UILayoutConstraintAxisHorizontal;
            row.alignment = UIStackViewAlignmentCenter;
            row.distribution = UIStackViewDistributionEqualSpacing;
            [stack addArrangedSubview:row];
        }
    }

}
- (void)openScreenshot:(UITapGestureRecognizer *)gesture {
    id tappedValue = objc_getAssociatedObject(gesture, @selector(openScreenshot:));
    NSString *tappedURL = LCASString(tappedValue);
    if (!tappedURL.length || !LCASResolveURL(tappedURL, self.sourceURL)) return;

    // Build the same validated screenshot sequence used by the detail-page gallery.
    NSArray *rawScreenshots = [self.app[@"screenshotURLs"] isKindOfClass:NSArray.class] ? self.app[@"screenshotURLs"] : @[];
    NSMutableArray<NSString *> *screenshots = [NSMutableArray array];
    for (id value in rawScreenshots) {
        NSString *candidate = LCASString(value);
        if (candidate.length && LCASResolveURL(candidate, self.sourceURL) && screenshots.count < 12) {
            [screenshots addObject:candidate];
        }
    }
    if (screenshots.count == 0) return;
    NSUInteger initialIndex = [screenshots indexOfObject:tappedURL];
    if (initialIndex == NSNotFound) initialIndex = 0;

    UIViewController *viewer = [UIViewController new];
    viewer.view.backgroundColor = UIColor.blackColor;

    UIScrollView *pager = [UIScrollView new];
    pager.translatesAutoresizingMaskIntoConstraints = NO;
    pager.pagingEnabled = YES;
    pager.directionalLockEnabled = YES;
    pager.alwaysBounceVertical = NO;
    pager.alwaysBounceHorizontal = NO;
    pager.showsHorizontalScrollIndicator = NO;
    pager.showsVerticalScrollIndicator = NO;
    pager.backgroundColor = UIColor.blackColor;
    [viewer.view addSubview:pager];

    UIStackView *pages = [UIStackView new];
    pages.translatesAutoresizingMaskIntoConstraints = NO;
    pages.axis = UILayoutConstraintAxisHorizontal;
    pages.alignment = UIStackViewAlignmentFill;
    pages.distribution = UIStackViewDistributionFill;
    pages.spacing = 0;
    [pager addSubview:pages];

    [NSLayoutConstraint activateConstraints:@[
        [pager.leadingAnchor constraintEqualToAnchor:viewer.view.leadingAnchor],
        [pager.trailingAnchor constraintEqualToAnchor:viewer.view.trailingAnchor],
        [pager.topAnchor constraintEqualToAnchor:viewer.view.topAnchor],
        [pager.bottomAnchor constraintEqualToAnchor:viewer.view.bottomAnchor],
        [pages.leadingAnchor constraintEqualToAnchor:pager.contentLayoutGuide.leadingAnchor],
        [pages.trailingAnchor constraintEqualToAnchor:pager.contentLayoutGuide.trailingAnchor],
        [pages.topAnchor constraintEqualToAnchor:pager.contentLayoutGuide.topAnchor],
        [pages.bottomAnchor constraintEqualToAnchor:pager.contentLayoutGuide.bottomAnchor],
        [pages.heightAnchor constraintEqualToAnchor:pager.frameLayoutGuide.heightAnchor]
    ]];

    for (NSString *imageURL in screenshots) {
        UIImageView *imageView = [UIImageView new];
        imageView.translatesAutoresizingMaskIntoConstraints = NO;
        imageView.backgroundColor = UIColor.blackColor;
        imageView.contentMode = UIViewContentModeScaleAspectFit;
        imageView.clipsToBounds = YES;
        [pages addArrangedSubview:imageView];
        [NSLayoutConstraint activateConstraints:@[
            [imageView.widthAnchor constraintEqualToAnchor:pager.frameLayoutGuide.widthAnchor],
            [imageView.heightAnchor constraintEqualToAnchor:pager.frameLayoutGuide.heightAnchor]
        ]];
        LCASLoadImage(imageView, imageURL, self.sourceURL, @"photo");
    }

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    close.tintColor = UIColor.whiteColor;
    close.backgroundColor = [UIColor colorWithWhite:0 alpha:0.28];
    close.layer.cornerRadius = 20;
    [viewer.view addSubview:close];
    [NSLayoutConstraint activateConstraints:@[
        [close.topAnchor constraintEqualToAnchor:viewer.view.safeAreaLayoutGuide.topAnchor constant:12],
        [close.trailingAnchor constraintEqualToAnchor:viewer.view.trailingAnchor constant:-18],
        [close.widthAnchor constraintEqualToConstant:40],
        [close.heightAnchor constraintEqualToConstant:40]
    ]];
    [close addTarget:self action:@selector(closeScreenshotViewer) forControlEvents:UIControlEventTouchUpInside];

    viewer.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:viewer animated:YES completion:^{
        CGFloat pageWidth = CGRectGetWidth(pager.bounds);
        if (pageWidth > 0) {
            [pager setContentOffset:CGPointMake(pageWidth * initialIndex, 0) animated:NO];
        }
    }];
}
- (void)closeScreenshotViewer { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)downloadIPAForVersion:(NSDictionary *)version {
    NSURL *url = LCASResolveURL(LCASString(version[@"downloadURL"]), self.sourceURL);
    if (!url) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:LCASL(@"Unavailable") message:LCASL(@"InvalidDownload") preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:LCASL(@"OK") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    UIAlertController *progress = [UIAlertController alertControllerWithTitle:LCASL(@"DownloadIPA") message:LCASL(@"Downloading") preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:progress animated:YES completion:nil];
    [[[NSURLSession sharedSession] downloadTaskWithURL:url completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [progress dismissViewControllerAnimated:YES completion:^{
                if (error || !location || ![response isKindOfClass:NSHTTPURLResponse.class] || ((NSHTTPURLResponse *)response).statusCode < 200 || ((NSHTTPURLResponse *)response).statusCode >= 300) {
                    UIAlertController *failed = [UIAlertController alertControllerWithTitle:LCASL(@"Unavailable") message:LCASL(@"NetworkFailure") preferredStyle:UIAlertControllerStyleAlert];
                    [failed addAction:[UIAlertAction actionWithTitle:LCASL(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                    [self presentViewController:failed animated:YES completion:nil];
                    return;
                }
                NSString *appName = LCASString(self.app[@"name"]) ?: @"App";
                appName = [[appName componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/:"]] componentsJoinedByString:@"_"];
                NSString *versionName = LCASString(version[@"version"]) ?: @"latest";
                NSURL *destination = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@.ipa", appName, versionName]]];
                [[NSFileManager defaultManager] removeItemAtURL:destination error:nil];
                NSError *moveError = nil;
                [[NSFileManager defaultManager] moveItemAtURL:location toURL:destination error:&moveError];
                if (moveError) return;
                UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[destination] applicationActivities:nil];
                if (share.popoverPresentationController) share.popoverPresentationController.sourceView = self.view;
                [self presentViewController:share animated:YES completion:nil];
            }];
        });
    }] resume];
}
- (void)installHistoricalVersion:(NSDictionary *)version {
    NSURL *url = LCASResolveURL(LCASString(version[@"downloadURL"]), self.sourceURL);
    if (!url) return;
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:LCASL(@"OlderVersions") message:[NSString stringWithFormat:@"%@ %@", LCASL(@"InstallVersion"), LCASString(version[@"version"]) ?: @""] preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:LCASL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [confirm addAction:[UIAlertAction actionWithTitle:LCASL(@"InstallVersion") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { LCASBeginIPAInstall(url); }]];
    [self presentViewController:confirm animated:YES completion:nil];
}
- (void)oldVersionTapped:(UIButton *)sender {
    NSDictionary *version = objc_getAssociatedObject(sender, @selector(oldVersionTapped:));
    if ([version isKindOfClass:NSDictionary.class]) [self installHistoricalVersion:version];
}
- (void)downloadLatestIPA { [self downloadIPAForVersion:LCASLatestVersion(self.app)]; }

- (void)installApp {
    NSDictionary *latest = LCASLatestVersion(self.app);
    NSString *download = LCASString(latest[@"downloadURL"]);
    NSURL *downloadURL = LCASResolveURL(download, self.sourceURL);
    if (!downloadURL) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:LCASL(@"Unavailable") message:LCASL(@"InvalidDownload") preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:LCASL(@"OK") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    Class helper = objc_getClass("LCUITweakHelper");
    SEL selectTab = NSSelectorFromString(@"selectTab:");
    if (helper && [helper respondsToSelector:selectTab]) {
        ((BOOL (*)(id, SEL, id))objc_msgSend)(helper, selectTab, @"apps");
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"InstallAppNotification" object:@{@"url": downloadURL}];
    });
}
@end

@implementation LCASAppDetailButton
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = touches.anyObject;
    self.trackingOrigin = [touch locationInView:self];
    self.cancelledByMovement = NO;
    [super touchesBegan:touches withEvent:event];
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = touches.anyObject;
    CGPoint point = [touch locationInView:self];
    if (hypot(point.x - self.trackingOrigin.x, point.y - self.trackingOrigin.y) > 12.0) {
        self.cancelledByMovement = YES;
        [self cancelTrackingWithEvent:event];
        return; // Do not let the superclass resume tracking after a drag.
    }
    [super touchesMoved:touches withEvent:event];
}
@end

@interface LCASAppRowCell : UITableViewCell
@property (nonatomic, strong) UIImageView *appIcon;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *metadataLabel;
@property (nonatomic, strong) UILabel *summaryLabel;
@property (nonatomic, strong) UIButton *openButton;
@property (nonatomic, strong) UIButton *installButton;
@property (nonatomic, strong) UIView *separatorView;
@property (nonatomic, assign) CGFloat rowHorizontalInset;
@property (nonatomic, copy) NSDictionary *app;
@property (nonatomic, copy) NSString *sourceURL;
@property (nonatomic, copy) void (^openHandler)(NSDictionary *app);
@property (nonatomic, copy) void (^installHandler)(NSDictionary *app);
- (void)configureWithApp:(NSDictionary *)app sourceURL:(NSString *)sourceURL;
@end

@implementation LCASAppRowCell
- (void)layoutSubviews {
    [super layoutSubviews];
    // Rows touch vertically and form one grouped surface; only the outer
    // container is rounded. Keep the 16pt horizontal page gutter.
    self.contentView.frame = CGRectInset(self.bounds, self.rowHorizontalInset, 0.0);
}
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.rowHorizontalInset = 16.0;
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    self.contentView.layer.cornerRadius = 18;
    self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    self.contentView.clipsToBounds = YES;

    self.appIcon = [UIImageView new];
    self.appIcon.translatesAutoresizingMaskIntoConstraints = NO;
    self.appIcon.contentMode = UIViewContentModeScaleAspectFill;
    self.appIcon.clipsToBounds = YES;
    self.appIcon.layer.cornerRadius = 13;
    self.appIcon.backgroundColor = UIColor.tertiarySystemFillColor;
    [NSLayoutConstraint activateConstraints:@[
        [self.appIcon.widthAnchor constraintEqualToConstant:56],
        [self.appIcon.heightAnchor constraintEqualToConstant:56]
    ]];

    self.nameLabel = [UILabel new];
    self.nameLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    self.nameLabel.numberOfLines = 1;
    self.metadataLabel = [UILabel new];
    self.metadataLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    self.metadataLabel.textColor = UIColor.secondaryLabelColor;
    self.metadataLabel.numberOfLines = 1;
    self.summaryLabel = [UILabel new];
    self.summaryLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption2];
    self.summaryLabel.textColor = UIColor.tertiaryLabelColor;
    self.summaryLabel.numberOfLines = 1;

    UIStackView *labels = [[UIStackView alloc] initWithArrangedSubviews:@[self.nameLabel, self.metadataLabel, self.summaryLabel]];
    labels.axis = UILayoutConstraintAxisVertical;
    labels.alignment = UIStackViewAlignmentLeading;
    labels.spacing = 3;
    // Text labels must not intercept touches intended for the full-width detail button.
    labels.userInteractionEnabled = NO;
    labels.translatesAutoresizingMaskIntoConstraints = NO;

    self.openButton = [LCASAppDetailButton buttonWithType:UIButtonTypeSystem];
    self.openButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.openButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    self.openButton.exclusiveTouch = YES;
    [self.openButton addTarget:self action:@selector(openTapped) forControlEvents:UIControlEventTouchUpInside];

    [self.openButton addSubview:self.appIcon];
    [self.openButton addSubview:labels];
    [NSLayoutConstraint activateConstraints:@[
        [self.appIcon.leadingAnchor constraintEqualToAnchor:self.openButton.leadingAnchor constant:0],
        [self.appIcon.centerYAnchor constraintEqualToAnchor:self.openButton.centerYAnchor],
        [labels.leadingAnchor constraintEqualToAnchor:self.appIcon.trailingAnchor constant:12],
        [labels.trailingAnchor constraintEqualToAnchor:self.openButton.trailingAnchor constant:-12],
        [labels.centerYAnchor constraintEqualToAnchor:self.openButton.centerYAnchor],
        [self.openButton.heightAnchor constraintGreaterThanOrEqualToConstant:80]
    ]];

    self.installButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.installButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.installButton setTitle:LCASL(@"Get") forState:UIControlStateNormal];
    self.installButton.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [self.installButton setTitleColor:UIColor.systemBlueColor forState:UIControlStateNormal];
    self.installButton.backgroundColor = UIColor.tertiarySystemFillColor;
    self.installButton.layer.cornerRadius = 15;
    self.installButton.contentEdgeInsets = UIEdgeInsetsMake(7, 16, 7, 16);
    [self.installButton addTarget:self action:@selector(installTapped) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *actions = [[UIStackView alloc] initWithArrangedSubviews:@[self.openButton, self.installButton]];
    actions.axis = UILayoutConstraintAxisHorizontal;
    actions.alignment = UIStackViewAlignmentCenter;
    actions.spacing = 8;
    actions.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:actions];
    self.separatorView = [UIView new];
    self.separatorView.translatesAutoresizingMaskIntoConstraints = NO;
    self.separatorView.backgroundColor = UIColor.separatorColor;
    [self.contentView addSubview:self.separatorView];
    [NSLayoutConstraint activateConstraints:@[
        [actions.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:20],
        [actions.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-20],
        [actions.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
        [actions.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],
        [self.separatorView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:20],
        [self.separatorView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-20],
        [self.separatorView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],
        [self.separatorView.heightAnchor constraintEqualToConstant:0.5],
        [self.openButton.widthAnchor constraintEqualToAnchor:actions.widthAnchor constant:-86],
        [self.installButton.widthAnchor constraintGreaterThanOrEqualToConstant:62]
    ]];
    [self.openButton setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [self.openButton setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [self.installButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.installButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return self;
}
- (void)prepareForReuse {
    [super prepareForReuse];
    self.app = nil;
    self.sourceURL = nil;
    self.openHandler = nil;
    self.installHandler = nil;
    self.appIcon.image = nil;
    self.nameLabel.text = nil;
    self.metadataLabel.text = nil;
    self.summaryLabel.text = nil;
    self.separatorView.hidden = NO;
}
- (void)configureWithApp:(NSDictionary *)app sourceURL:(NSString *)sourceURL {
    if (![app isKindOfClass:NSDictionary.class]) app = @{};
    if (![sourceURL isKindOfClass:NSString.class]) sourceURL = @"";
    self.app = app;
    self.sourceURL = sourceURL;
    NSString *name = LCASString(app[@"name"]) ?: @"";
    NSString *developer = LCASString(app[@"developerName"]) ?: LCASString(app[@"bundleIdentifier"]) ?: @"";
    NSArray *versions = [app[@"versions"] isKindOfClass:NSArray.class] ? app[@"versions"] : @[];
    NSDictionary *latest = versions.count && [versions.firstObject isKindOfClass:NSDictionary.class] ? versions.firstObject : nil;
    NSString *version = LCASString(latest[@"version"]) ?: LCASString(app[@"version"]);
    self.nameLabel.text = name;
    self.metadataLabel.text = version.length ? [NSString stringWithFormat:@"%@  ·  %@", developer, version] : developer;
    self.summaryLabel.text = LCASString(app[@"subtitle"]) ?: LCASString(app[@"localizedDescription"]) ?: LCASString(app[@"versionDescription"]) ?: @"";
    self.openButton.accessibilityLabel = [NSString stringWithFormat:@"View %@", name];
    self.installButton.accessibilityLabel = [NSString stringWithFormat:@"Get %@", name];
    LCASLoadImage(self.appIcon, LCASString(app[@"iconURL"]), sourceURL, @"app.fill");
}
- (void)openTapped { if (self.openHandler && self.app) self.openHandler(self.app); }
- (void)installTapped { if (self.installHandler && self.app) self.installHandler(self.app); }
@end

@interface LCASSourceDetailViewController : UIViewController <UISearchResultsUpdating, UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, copy) NSString *sourceURL;
@property (nonatomic, copy) NSDictionary *source;
@property (nonatomic, copy) NSString *searchText;
@property (nonatomic, copy) void (^refreshHandler)(void);
@property (nonatomic, copy) void (^removeHandler)(void);
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<NSDictionary *> *allApps;
@property (nonatomic, strong) NSArray<NSDictionary *> *filteredApps;
@property (nonatomic, strong) NSArray<NSDictionary *> *visibleApps;
@property (nonatomic, strong) UIView *tableHeader;
@property (nonatomic, strong) UILabel *appsSectionLabel;
@property (nonatomic, strong) NSLayoutConstraint *headerWidthConstraint;
@property (nonatomic, assign) NSUInteger searchGeneration;
@end

@implementation LCASSourceDetailViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    if (![self.source isKindOfClass:NSDictionary.class]) self.source = @{};
    if (![self.sourceURL isKindOfClass:NSString.class]) self.sourceURL = @"";
    self.title = LCASString(self.source[@"name"]) ?: LCASL(@"Source");
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.searchText = @"";
    NSArray *rawApps = [self.source[@"apps"] isKindOfClass:NSArray.class] ? self.source[@"apps"] : @[];
    NSMutableArray *validApps = [NSMutableArray arrayWithCapacity:rawApps.count];
    for (id app in rawApps) if ([app isKindOfClass:NSDictionary.class] && LCASString(app[@"name"]).length) [validApps addObject:app];
    self.allApps = [validApps copy];
    self.filteredApps = self.allApps;
    self.visibleApps = [self.filteredApps subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)30, self.filteredApps.count))];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = LCASL(@"Search");
    self.searchController.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchController.searchBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.definesPresentationContext = YES;
    [self.view addSubview:self.searchController.searchBar];

    UIBarButtonItem *refreshItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.clockwise"] style:UIBarButtonItemStylePlain target:self action:@selector(refreshSource)];
    UIAction *refreshAction = [UIAction actionWithTitle:LCASL(@"Update") image:[UIImage systemImageNamed:@"arrow.clockwise"] identifier:nil handler:^(__kindof UIAction *action) { [self refreshSource]; }];
    UIAction *removeAction = [UIAction actionWithTitle:LCASL(@"RemoveSource") image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(__kindof UIAction *action) {
        UIAlertController *confirm = [UIAlertController alertControllerWithTitle:LCASL(@"ConfirmDelete") message:LCASL(@"DeleteMessage") preferredStyle:UIAlertControllerStyleAlert];
        [confirm addAction:[UIAlertAction actionWithTitle:LCASL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
        [confirm addAction:[UIAlertAction actionWithTitle:LCASL(@"Remove") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) { if (self.removeHandler) self.removeHandler(); [self.navigationController popViewControllerAnimated:YES]; }]];
        [self presentViewController:confirm animated:YES completion:nil];
    }];
    UIBarButtonItem *menuItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"] menu:[UIMenu menuWithTitle:LCASL(@"Manage") children:@[refreshAction, removeAction]]];
    self.navigationItem.rightBarButtonItems = @[menuItem, refreshItem];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    // Details are opened exclusively by the app row's explicit tap button.
    // UITableView selection is disabled so scroll/drag gestures cannot navigate.
    self.tableView.allowsSelection = NO;
    self.tableView.allowsMultipleSelection = NO;
    // Lock the scroll view to its dominant axis: this page is vertically scrollable only.
    self.tableView.directionalLockEnabled = YES;
    self.tableView.alwaysBounceHorizontal = NO;
    self.tableView.showsHorizontalScrollIndicator = NO;
    // Match the Sources home page: use the standard, automatically fading
    // system vertical scroll indicator with no custom indicator styling.
    self.tableView.showsVerticalScrollIndicator = YES;
    self.tableView.indicatorStyle = UIScrollViewIndicatorStyleDefault;
    // Keep the table view full-width, matching the Sources home scroll view.
    // Card insets are applied by the cell itself, never by negative indicator insets.
    self.tableView.scrollIndicatorInsets = UIEdgeInsetsZero;
    self.tableView.contentInset = UIEdgeInsetsMake(10, 0, 24, 0);
    self.tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentAutomatic;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 92;
    self.tableView.estimatedRowHeight = 92;
    [self.tableView registerClass:LCASAppRowCell.class forCellReuseIdentifier:@"LCASAppRowCell"];
    [self.view addSubview:self.tableView];
    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.searchController.searchBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.searchController.searchBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.searchController.searchBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:4],
        [self.tableView.topAnchor constraintEqualToAnchor:self.searchController.searchBar.bottomAnchor constant:4],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
    self.tableHeader = [self buildSourceHeader];
    self.tableView.tableHeaderView = self.tableHeader;
    [self updateHeaderSize];
    UILabel *empty = [UILabel new];
    empty.text = self.allApps.count ? LCASL(@"NoResults") : LCASL(@"NoApps");
    empty.textColor = UIColor.secondaryLabelColor;
    empty.textAlignment = NSTextAlignmentCenter;
    empty.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    self.tableView.backgroundView = empty;
    empty.hidden = self.filteredApps.count > 0;
}
- (UIView *)buildSourceHeader {
    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14;
    stack.layoutMargins = UIEdgeInsetsMake(12, 16, 16, 16);
    stack.layoutMarginsRelativeArrangement = YES;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    self.headerWidthConstraint = [stack.widthAnchor constraintEqualToConstant:MAX(1, CGRectGetWidth(self.view.bounds))];
    self.headerWidthConstraint.active = YES;

    UIStackView *hero = [UIStackView new];
    hero.axis = UILayoutConstraintAxisHorizontal;
    hero.alignment = UIStackViewAlignmentCenter;
    hero.spacing = 14;
    UIImageView *icon = [UIImageView new];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.contentMode = UIViewContentModeScaleAspectFill;
    icon.clipsToBounds = YES;
    icon.layer.cornerRadius = 18;
    icon.backgroundColor = UIColor.tertiarySystemFillColor;
    [NSLayoutConstraint activateConstraints:@[[icon.widthAnchor constraintEqualToConstant:72],[icon.heightAnchor constraintEqualToConstant:72]]];
    [hero addArrangedSubview:icon];
    UIStackView *headings = [UIStackView new];
    headings.axis = UILayoutConstraintAxisVertical;
    headings.spacing = 5;
    UILabel *name = [UILabel new];
    name.text = LCASString(self.source[@"name"]) ?: LCASL(@"Source");
    name.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
    name.numberOfLines = 2;
    [headings addArrangedSubview:name];
    NSString *identifier = LCASString(self.source[@"identifier"]);
    if (identifier.length) {
        UILabel *label = [UILabel new];
        label.text = identifier;
        label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
        label.textColor = UIColor.secondaryLabelColor;
        [headings addArrangedSubview:label];
    }
    [hero addArrangedSubview:headings];
    [stack addArrangedSubview:hero];
    LCASLoadImage(icon, LCASString(self.source[@"iconURL"]), self.sourceURL, @"shippingbox");

    NSString *subtitle = LCASString(self.source[@"subtitle"]);
    if (subtitle.length) {
        UILabel *label = [UILabel new]; label.text = subtitle; label.numberOfLines = 0;
        label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        [stack addArrangedSubview:label];
    }
    NSString *description = LCASString(self.source[@"description"]);
    if (description.length) {
        UILabel *label = [UILabel new]; label.text = description; label.numberOfLines = 0;
        label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        label.textColor = UIColor.secondaryLabelColor;
        [stack addArrangedSubview:label];
    }
    NSString *website = LCASString(self.source[@"website"]);
    if (website.length) {
        UIButton *link = [UIButton buttonWithType:UIButtonTypeSystem];
        [link setTitle:website forState:UIControlStateNormal];
        link.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        [link addTarget:self action:@selector(openWebsite) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:link];
    }
    self.appsSectionLabel = [UILabel new];
    self.appsSectionLabel.text = [NSString stringWithFormat:LCASL(@"AppsSection"), (unsigned long)self.allApps.count];
    self.appsSectionLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle3];
    [stack addArrangedSubview:self.appsSectionLabel];
    return stack;
}
- (void)updateHeaderSize {
    if (!self.tableView || !self.tableHeader || !self.headerWidthConstraint) return;
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (!isfinite(width) || width <= 0) return;
    self.headerWidthConstraint.constant = width;
    self.tableHeader.frame = CGRectMake(0, 0, width, MAX(1, CGRectGetHeight(self.tableHeader.frame)));
    CGSize size = [self.tableHeader systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat height = ceil(size.height);
    if (fabs(CGRectGetHeight(self.tableHeader.frame) - height) > 0.5 || fabs(CGRectGetWidth(self.tableHeader.frame) - width) > 0.5) {
        self.tableHeader.frame = CGRectMake(0, 0, width, height);
        self.tableView.tableHeaderView = self.tableHeader;
    }
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self updateHeaderSize];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)MIN(self.visibleApps.count, (NSUInteger)NSIntegerMax);
}
- (void)loadNextAppBatch {
    if (!self.tableView || !self.visibleApps || !self.filteredApps) return;
    NSUInteger current = self.visibleApps.count;
    if (current >= self.filteredApps.count) return;
    NSUInteger next = MIN(current + 30, self.filteredApps.count);
    self.visibleApps = [self.filteredApps subarrayWithRange:NSMakeRange(0, next)];
    NSMutableArray<NSIndexPath *> *paths = [NSMutableArray arrayWithCapacity:next - current];
    for (NSUInteger row = current; row < next; row++) [paths addObject:[NSIndexPath indexPathForRow:row inSection:0]];
    // The previous final row now becomes an interior row in the grouped list.
    LCASAppRowCell *previousLast = (LCASAppRowCell *)[self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)current - 1 inSection:0]];
    previousLast.separatorView.hidden = NO;
    [self.tableView insertRowsAtIndexPaths:paths withRowAnimation:UITableViewRowAnimationFade];
}
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView != self.tableView || self.visibleApps.count >= self.filteredApps.count) return;
    CGFloat remaining = scrollView.contentSize.height - (scrollView.contentOffset.y + scrollView.bounds.size.height);
    if (remaining < 500) [self loadNextAppBatch];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    LCASAppRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LCASAppRowCell" forIndexPath:indexPath];
    if (indexPath.section != 0 || indexPath.row < 0 || (NSUInteger)indexPath.row >= self.visibleApps.count) return cell;
    id candidate = self.visibleApps[(NSUInteger)indexPath.row];
    if (![candidate isKindOfClass:NSDictionary.class]) return cell;
    NSDictionary *app = candidate;
    [cell configureWithApp:app sourceURL:self.sourceURL];
    // Render the app list as one grouped card: only the first and last rows
    // receive outer corner radii; adjoining rows stay square at the seams.
    NSUInteger rowCount = self.visibleApps.count;
    UIRectCorner corners = 0;
    if (rowCount == 1) {
        corners = UIRectCornerAllCorners;
    } else if (indexPath.row == 0) {
        corners = UIRectCornerTopLeft | UIRectCornerTopRight;
    } else if (indexPath.row == rowCount - 1) {
        corners = UIRectCornerBottomLeft | UIRectCornerBottomRight;
    }
    cell.contentView.layer.cornerRadius = corners ? 18.0 : 0.0;
    cell.separatorView.hidden = (indexPath.row == (NSInteger)rowCount - 1);
    if (@available(iOS 11.0, *)) {
        CACornerMask mask = 0;
        if (corners & UIRectCornerTopLeft) mask |= kCALayerMinXMinYCorner;
        if (corners & UIRectCornerTopRight) mask |= kCALayerMaxXMinYCorner;
        if (corners & UIRectCornerBottomLeft) mask |= kCALayerMinXMaxYCorner;
        if (corners & UIRectCornerBottomRight) mask |= kCALayerMaxXMaxYCorner;
        cell.contentView.layer.maskedCorners = mask;
    }
    __weak typeof(self) weakSelf = self;
    cell.openHandler = ^(NSDictionary *selectedApp) {
        LCASAppDetailViewController *detail = [LCASAppDetailViewController new];
        detail.app = selectedApp;
        detail.sourceURL = weakSelf.sourceURL;
        [weakSelf.navigationController pushViewController:detail animated:YES];
    };
    cell.installHandler = ^(NSDictionary *selectedApp) { [weakSelf installApp:selectedApp]; };
    return cell;
}
- (void)installApp:(NSDictionary *)app {
    if (![app isKindOfClass:NSDictionary.class]) return;
    NSDictionary *latest = LCASLatestVersion(app);
    NSURL *downloadURL = LCASResolveURL(LCASString(latest[@"downloadURL"]), self.sourceURL);
    if (!downloadURL) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:LCASL(@"Unavailable") message:LCASL(@"InvalidDownload") preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:LCASL(@"OK") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    Class helper = objc_getClass("LCUITweakHelper");
    SEL selectTab = NSSelectorFromString(@"selectTab:");
    if (helper && [helper respondsToSelector:selectTab]) ((BOOL (*)(id, SEL, id))objc_msgSend)(helper, selectTab, @"apps");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"InstallAppNotification" object:@{@ "url": downloadURL}];
    });
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    NSString *query = [searchController.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString ?: @"";
    NSUInteger generation = ++self.searchGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (generation != self.searchGeneration) return;
        NSArray<NSDictionary *> *apps = self.allApps;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSArray<NSDictionary *> *matches = apps;
            if (query.length) {
                NSMutableArray *filtered = [NSMutableArray array];
                for (NSDictionary *app in apps) {
                    NSString *terms = [[@[LCASString(app[@"name"]) ?: @"", LCASString(app[@"developerName"]) ?: @"", LCASString(app[@"bundleIdentifier"]) ?: @"", LCASString(app[@"subtitle"]) ?: @"", LCASString(app[@"localizedDescription"]) ?: @""] componentsJoinedByString:@" "] lowercaseString];
                    if ([terms containsString:query]) [filtered addObject:app];
                }
                matches = [filtered copy];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (generation != self.searchGeneration) return;
                self.filteredApps = matches;
                self.visibleApps = [matches subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)30, matches.count))];
                [self.tableView reloadData];
                if ([self.tableView.backgroundView isKindOfClass:UILabel.class]) ((UILabel *)self.tableView.backgroundView).hidden = self.filteredApps.count > 0;
            });
        });
    });
}
- (void)refreshSource { if (self.refreshHandler) self.refreshHandler(); }
- (void)openWebsite {
    NSURL *url = LCASResolveURL(LCASString(self.source[@"website"]), self.sourceURL);
    if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}
@end


@interface LCAppStoreSourcesViewController : UIViewController <UISearchResultsUpdating, UIGestureRecognizerDelegate, UIScrollViewDelegate>
@property (nonatomic, copy) NSString *searchText;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *contentStack;
@property (nonatomic, strong) UILabel *summaryLabel;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@property (nonatomic, strong) UILabel *yourSourcesHeadingLabel;
@property (nonatomic, strong) NSMutableArray<NSString *> *sourceURLs;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary *> *sourceData;
@property (nonatomic, strong) NSMutableSet<NSString *> *loadingURLs;
@property (nonatomic, copy) NSString *openSwipeSourceURL;
@property (nonatomic, weak) LCASSourceCard *activeSwipeCard;
@end


@interface LCASAppUpdatesViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating>
@property (nonatomic, copy) NSDictionary *sourceData;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, copy) NSString *searchText;
@property (nonatomic, copy) NSArray<NSDictionary *> *updates;
@property (nonatomic, copy) NSArray<NSDictionary *> *filteredUpdates;
@end

@implementation LCASAppUpdatesViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = LCASL(@"AppUpdates");
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.searchText = @"";
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = LCASL(@"Search");
    self.searchController.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchController.searchBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.definesPresentationContext = YES;
    [self.view addSubview:self.searchController.searchBar];
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.allowsSelection = NO;
    self.tableView.directionalLockEnabled = YES;
    self.tableView.alwaysBounceHorizontal = NO;
    self.tableView.showsHorizontalScrollIndicator = NO;
    self.tableView.showsVerticalScrollIndicator = YES;
    self.tableView.scrollIndicatorInsets = UIEdgeInsetsZero;
    self.tableView.contentInset = UIEdgeInsetsMake(10, 0, 24, 0);
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 92;
    self.tableView.estimatedRowHeight = 92;
    [self.tableView registerClass:LCASAppRowCell.class forCellReuseIdentifier:@"LCASUpdateAppRow"];
    [self.view addSubview:self.tableView];
    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.searchController.searchBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.searchController.searchBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.searchController.searchBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:4],
        [self.tableView.topAnchor constraintEqualToAnchor:self.searchController.searchBar.bottomAnchor constant:4],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
    [self rebuildUpdates];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildUpdates];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    self.searchText = searchController.searchBar.text ?: @"";
    [self applyFilter];
}
- (void)rebuildUpdates {
    Class helper = objc_getClass("LCUITweakHelper");
    NSMutableArray *models = [NSMutableArray array];
    SEL appsSel = NSSelectorFromString(@"apps");
    SEL hiddenSel = NSSelectorFromString(@"hiddenApps");
    if (helper && [helper respondsToSelector:appsSel]) {
        id result = ((id (*)(id, SEL))objc_msgSend)(helper, appsSel);
        if ([result isKindOfClass:NSArray.class]) [models addObjectsFromArray:result];
    }
    if (helper && [helper respondsToSelector:hiddenSel]) {
        id result = ((id (*)(id, SEL))objc_msgSend)(helper, hiddenSel);
        if ([result isKindOfClass:NSArray.class]) [models addObjectsFromArray:result];
    }
    NSMutableDictionary *installed = [NSMutableDictionary dictionary];
    for (id model in models) {
        SEL bundleSel = NSSelectorFromString(@"bundleIdentifier");
        SEL versionSel = NSSelectorFromString(@"version");
        if (![model respondsToSelector:bundleSel] || ![model respondsToSelector:versionSel]) continue;
        NSString *bundle = LCASString(((id (*)(id, SEL))objc_msgSend)(model, bundleSel));
        NSString *version = LCASString(((id (*)(id, SEL))objc_msgSend)(model, versionSel));
        if (bundle.length && version.length) installed[bundle] = version;
    }
    NSMutableArray *matches = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSString *url in self.sourceData) {
        NSDictionary *source = self.sourceData[url];
        NSArray *apps = [source[@"apps"] isKindOfClass:NSArray.class] ? source[@"apps"] : @[];
        for (id candidate in apps) {
            if (![candidate isKindOfClass:NSDictionary.class]) continue;
            NSString *bundle = LCASString(candidate[@"bundleIdentifier"]);
            NSString *installedVersion = bundle.length ? installed[bundle] : nil;
            if (!installedVersion || [seen containsObject:bundle]) continue;
            NSString *latestVersion = LCASString(LCASLatestVersion(candidate)[@"version"]);
            if (!latestVersion.length || [latestVersion compare:installedVersion options:NSNumericSearch] != NSOrderedDescending) continue;
            NSMutableDictionary *app = [candidate mutableCopy];
            app[@"_installedVersion"] = installedVersion;
            [matches addObject:@{@"app":app, @"url":url}];
            [seen addObject:bundle];
        }
    }
    self.updates = [matches copy];
    [self applyFilter];
}
- (void)applyFilter {
    NSString *q = self.searchText.lowercaseString ?: @"";
    if (!q.length) self.filteredUpdates = self.updates ?: @[];
    else {
        NSMutableArray *result = [NSMutableArray array];
        for (NSDictionary *entry in self.updates) {
            NSDictionary *app = entry[@"app"];
            NSString *haystack = [[NSString stringWithFormat:@"%@ %@ %@",
                LCASString(app[@"name"]) ?: @"", LCASString(app[@"developerName"]) ?: @"",
                LCASString(app[@"bundleIdentifier"]) ?: @""] lowercaseString];
            if ([haystack containsString:q]) [result addObject:entry];
        }
        self.filteredUpdates = result;
    }
    [self.tableView reloadData];
    UILabel *empty = [UILabel new];
    empty.text = self.updates.count ? LCASL(@"NoResults") : LCASL(@"NoUpdates");
    empty.textColor = UIColor.secondaryLabelColor;
    empty.textAlignment = NSTextAlignmentCenter;
    empty.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    empty.numberOfLines = 0;
    self.tableView.backgroundView = empty;
    empty.hidden = self.filteredUpdates.count > 0;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.filteredUpdates.count;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    LCASAppRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LCASUpdateAppRow" forIndexPath:indexPath];
    NSDictionary *entry = self.filteredUpdates[indexPath.row];
    NSDictionary *app = entry[@"app"];
    NSString *url = entry[@"url"];
    [cell configureWithApp:app sourceURL:url];
    NSString *installedVersion = LCASString(app[@"_installedVersion"]) ?: @"?";
    NSString *latestVersion = LCASString(LCASLatestVersion(app)[@"version"]) ?: @"?";
    cell.metadataLabel.text = [NSString stringWithFormat:@"%@  ·  %@ → %@",
        LCASString(app[@"developerName"]) ?: LCASString(app[@"bundleIdentifier"]) ?: @"", installedVersion, latestVersion];
    [cell.installButton setTitle:LCASL(@"Update") forState:UIControlStateNormal];
    cell.installButton.accessibilityLabel = [NSString stringWithFormat:@"%@ %@", LCASL(@"Update"), LCASString(app[@"name"]) ?: @""];
    UIRectCorner corners = self.filteredUpdates.count == 1 ? UIRectCornerAllCorners :
        (indexPath.row == 0 ? (UIRectCornerTopLeft | UIRectCornerTopRight) :
        (indexPath.row == self.filteredUpdates.count - 1 ? (UIRectCornerBottomLeft | UIRectCornerBottomRight) : 0));
    cell.contentView.layer.cornerRadius = corners ? 18.0 : 0.0;
    if (@available(iOS 11.0, *)) {
        CACornerMask mask = 0;
        if (corners & UIRectCornerTopLeft) mask |= kCALayerMinXMinYCorner;
        if (corners & UIRectCornerTopRight) mask |= kCALayerMaxXMinYCorner;
        if (corners & UIRectCornerBottomLeft) mask |= kCALayerMinXMaxYCorner;
        if (corners & UIRectCornerBottomRight) mask |= kCALayerMaxXMaxYCorner;
        cell.contentView.layer.maskedCorners = mask;
    }
    cell.separatorView.hidden = indexPath.row == self.filteredUpdates.count - 1;
    __weak typeof(self) weakSelf = self;
    cell.openHandler = ^(NSDictionary *selected) {
        LCASAppDetailViewController *detail = [LCASAppDetailViewController new];
        detail.app = selected;
        detail.sourceURL = url;
        detail.isUpdate = YES;
        [weakSelf.navigationController pushViewController:detail animated:YES];
    };
    cell.installHandler = ^(NSDictionary *selected) {
        NSURL *downloadURL = LCASResolveURL(LCASString(LCASLatestVersion(selected)[@"downloadURL"]), url);
        if (!downloadURL) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:LCASL(@"Unavailable") message:LCASL(@"InvalidDownload") preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:LCASL(@"OK") style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf presentViewController:alert animated:YES completion:nil];
            return;
        }
        Class tabHelper = objc_getClass("LCUITweakHelper");
        SEL selectTab = NSSelectorFromString(@"selectTab:");
        if (tabHelper && [tabHelper respondsToSelector:selectTab]) ((BOOL (*)(id, SEL, id))objc_msgSend)(tabHelper, selectTab, @"apps");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:@"InstallAppNotification" object:@{@"url":downloadURL}];
        });
    };
    return cell;
}
@end

@interface LCASAllAppsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, copy) NSDictionary *sourceData;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UILabel *countLabel;
@property (nonatomic, copy) NSString *searchText;
@property (nonatomic, copy) NSArray<NSDictionary *> *allEntries;
@property (nonatomic, copy) NSArray<NSDictionary *> *filteredEntries;
@property (nonatomic, assign) NSInteger sortMode;
@property (nonatomic, assign) NSUInteger processingGeneration;
@property (nonatomic, assign) BOOL isBuildingEntries;
@end
@implementation LCASAllAppsViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = LCASL(@"AllApps");
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.searchText = @"";
    self.sortMode = 1;
    self.allEntries = @[];
    self.filteredEntries = @[];
    // Keep search embedded in the fixed header while the table scrolls below.
    // A plain UISearchBar avoids UISearchController moving it during activation.
    self.searchBar = [UISearchBar new];
    self.searchBar.delegate = self;
    self.searchBar.placeholder = LCASL(@"Search");
    self.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchBar.backgroundColor = UIColor.clearColor;
    [self.searchBar setBackgroundImage:[UIImage new]];
    self.searchBar.translatesAutoresizingMaskIntoConstraints = NO;
    if (@available(iOS 13.0, *)) {
        self.searchBar.searchTextField.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        self.searchBar.searchTextField.layer.cornerRadius = 11.0;
        self.searchBar.searchTextField.layer.cornerCurve = kCACornerCurveContinuous;
        self.searchBar.searchTextField.clipsToBounds = YES;
    }
    [self.view addSubview:self.searchBar];
    self.countLabel = [UILabel new];
    self.countLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.countLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.countLabel.textColor = UIColor.secondaryLabelColor;
    self.countLabel.text = [NSString stringWithFormat:LCASL(@"AllAppsCount"), (unsigned long)0];
    [self.view addSubview:self.countLabel];
    [self updateSortMenu];
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.allowsSelection = NO;
    self.tableView.directionalLockEnabled = YES;
    self.tableView.alwaysBounceHorizontal = NO;
    self.tableView.showsVerticalScrollIndicator = YES;
    self.tableView.contentInset = UIEdgeInsetsMake(10, 0, 24, 0);
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 92;
    [self.tableView registerClass:LCASAppRowCell.class forCellReuseIdentifier:@"LCASAllAppsRow"];
    [self.view addSubview:self.tableView];
    [NSLayoutConstraint activateConstraints:@[
        [self.searchBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.searchBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.searchBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:4],
        [self.countLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [self.countLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.trailingAnchor constant:-20],
        [self.countLabel.topAnchor constraintEqualToAnchor:self.searchBar.bottomAnchor constant:2],
        [self.countLabel.heightAnchor constraintGreaterThanOrEqualToConstant:20],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.topAnchor constraintEqualToAnchor:self.countLabel.bottomAnchor constant:4],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(sourceDataDidChange:) name:LCASSourceDataDidChangeNotification object:nil];
    [self rebuildEntries];
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self name:LCASSourceDataDidChangeNotification object:nil];
}
- (void)sourceDataDidChange:(NSNotification *)notification {
    NSDictionary *updated = notification.userInfo[@"sourceData"];
    if (![updated isKindOfClass:NSDictionary.class]) return;
    self.sourceData = [updated copy];
    [self rebuildEntries];
}
- (void)rebuildEntries {
    self.isBuildingEntries = YES;
    NSUInteger generation = ++self.processingGeneration;
    NSDictionary *sourceSnapshot = [self.sourceData copy] ?: @{};
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableArray *entries = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        NSArray<NSString *> *sourceURLs = [[sourceSnapshot allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        for (NSString *sourceURL in sourceURLs) {
            NSDictionary *source = [sourceSnapshot[sourceURL] isKindOfClass:NSDictionary.class] ? sourceSnapshot[sourceURL] : @{};
            NSArray *apps = [source[@"apps"] isKindOfClass:NSArray.class] ? source[@"apps"] : @[];
            for (id raw in apps) {
                if (![raw isKindOfClass:NSDictionary.class]) continue;
                NSDictionary *app = raw;
                NSString *bundle = LCASString(app[@"bundleIdentifier"]);
                NSString *identity = bundle.length ? bundle.lowercaseString : [NSString stringWithFormat:@"%@|%@", LCASString(app[@"name"]) ?: @"", sourceURL];
                if ([seen containsObject:identity]) continue;
                [seen addObject:identity];
                NSDate *date = LCASVersionDate(LCASLatestVersion(app));
                [entries addObject:@{@"app":app, @"url":sourceURL, @"date":date ?: [NSNull null]}];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation != self.processingGeneration) return;
            self.allEntries = [entries copy];
            self.countLabel.text = [NSString stringWithFormat:LCASL(@"AllAppsCount"), (unsigned long)self.allEntries.count];
            self.isBuildingEntries = NO;
            [self applyFilter];
        });
    });
}
- (void)updateSortMenu {
    UIBarButtonItem *sortItem = self.navigationItem.rightBarButtonItem;
    if (!sortItem) {
        sortItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.up.arrow.down"]
                                                    style:UIBarButtonItemStylePlain
                                                   target:self
                                                   action:@selector(showSortOptions)];
        self.navigationItem.rightBarButtonItem = sortItem;
    }
    if (@available(iOS 14.0, *)) {
        __weak typeof(self) weakSelf = self;
        UIAction *nameAction = [UIAction actionWithTitle:LCASL(@"SortName")
            image:[UIImage systemImageNamed:@"textformat.abc"]
            identifier:nil
            discoverabilityTitle:nil
            attributes:(UIMenuElementAttributes)0
            state:(self.sortMode == 0 ? UIMenuElementStateOn : UIMenuElementStateOff)
            handler:^(__kindof UIAction *action) {
                weakSelf.sortMode = 0;
                [weakSelf updateSortMenu];
                [weakSelf applyFilter];
            }];
        UIAction *updatedAction = [UIAction actionWithTitle:LCASL(@"SortUpdated")
            image:[UIImage systemImageNamed:@"clock"]
            identifier:nil
            discoverabilityTitle:nil
            attributes:(UIMenuElementAttributes)0
            state:(self.sortMode == 1 ? UIMenuElementStateOn : UIMenuElementStateOff)
            handler:^(__kindof UIAction *action) {
                weakSelf.sortMode = 1;
                [weakSelf updateSortMenu];
                [weakSelf applyFilter];
            }];
        sortItem.menu = [UIMenu menuWithTitle:@"" children:@[updatedAction, nameAction]];
    }
}
- (void)showSortOptions {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:LCASL(@"SortUpdated") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        weakSelf.sortMode = 1;
        [weakSelf updateSortMenu];
        [weakSelf applyFilter];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LCASL(@"SortName") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        weakSelf.sortMode = 0;
        [weakSelf updateSortMenu];
        [weakSelf applyFilter];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LCASL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *popover = sheet.popoverPresentationController;
    if (popover) popover.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:sheet animated:YES completion:nil];
}
- (void)searchBarTextDidBeginEditing:(UISearchBar *)searchBar {
    [searchBar setShowsCancelButton:YES animated:YES];
}
- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    self.searchText = searchText ?: @"";
    if (!self.isBuildingEntries) [self applyFilter];
}
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    [searchBar setShowsCancelButton:NO animated:YES];
}
- (void)searchBarCancelButtonClicked:(UISearchBar *)searchBar {
    searchBar.text = @"";
    self.searchText = @"";
    [searchBar setShowsCancelButton:NO animated:YES];
    [searchBar resignFirstResponder];
    if (!self.isBuildingEntries) [self applyFilter];
}
- (void)applyFilter {
    if (self.isBuildingEntries) return;
    NSUInteger generation = ++self.processingGeneration;
    NSArray<NSDictionary *> *entries = [self.allEntries copy] ?: @[];
    NSString *query = [self.searchText.lowercaseString copy] ?: @"";
    NSInteger sortMode = self.sortMode;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (generation != self.processingGeneration) return;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSMutableArray *result = [NSMutableArray array];
            for (NSDictionary *entry in entries) {
                NSDictionary *app = entry[@"app"];
                NSString *haystack = [[NSString stringWithFormat:@"%@ %@ %@ %@",
                    LCASString(app[@"name"]) ?: @"",
                    LCASString(app[@"developerName"]) ?: @"",
                    LCASString(app[@"bundleIdentifier"]) ?: @"",
                    LCASString(app[@"subtitle"]) ?: @""] lowercaseString];
                if (!query.length || [haystack containsString:query]) [result addObject:entry];
            }
            [result sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                NSString *nameA = LCASString(a[@"app"][@"name"]) ?: @"";
                NSString *nameB = LCASString(b[@"app"][@"name"]) ?: @"";
                NSComparisonResult comparison = NSOrderedSame;
                if (sortMode == 0) comparison = [nameA localizedCaseInsensitiveCompare:nameB];
                else {
                    id dateA = a[@"date"], dateB = b[@"date"];
                    if (dateA != [NSNull null] && dateB != [NSNull null]) comparison = [dateB compare:dateA];
                    else if (dateA == [NSNull null] && dateB != [NSNull null]) comparison = NSOrderedDescending;
                    else if (dateA != [NSNull null] && dateB == [NSNull null]) comparison = NSOrderedAscending;
                }
                if (comparison == NSOrderedSame) comparison = [nameA localizedCaseInsensitiveCompare:nameB];
                if (comparison == NSOrderedSame) {
                    NSString *bundleA = LCASString(a[@"app"][@"bundleIdentifier"]) ?: @"";
                    NSString *bundleB = LCASString(b[@"app"][@"bundleIdentifier"]) ?: @"";
                    comparison = [bundleA localizedCaseInsensitiveCompare:bundleB];
                }
                if (comparison == NSOrderedSame) comparison = [LCASString(a[@"url"]) compare:LCASString(b[@"url"]) options:NSLiteralSearch];
                return comparison;
            }];
            NSArray *filtered = [result copy];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (generation != self.processingGeneration) return;
                self.filteredEntries = filtered;
                [self.tableView reloadData];
                UILabel *empty = [UILabel new];
                empty.text = self.allEntries.count ? LCASL(@"NoResults") : LCASL(@"NoApps");
                empty.textColor = UIColor.secondaryLabelColor;
                empty.textAlignment = NSTextAlignmentCenter;
                empty.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
                self.tableView.backgroundView = empty;
                empty.hidden = filtered.count > 0;
            });
        });
    });
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.filteredEntries.count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    LCASAppRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LCASAllAppsRow" forIndexPath:indexPath];
    NSDictionary *entry = self.filteredEntries[indexPath.row];
    NSDictionary *app = entry[@"app"];
    NSString *url = entry[@"url"];
    [cell configureWithApp:app sourceURL:url];
    NSString *date = LCASFormattedVersionDate(LCASLatestVersion(app));
    if (date.length) cell.metadataLabel.text = [NSString stringWithFormat:@"%@  ·  %@", LCASString(app[@"developerName"]) ?: @"", date];
    UIRectCorner corners = self.filteredEntries.count == 1 ? UIRectCornerAllCorners :
        (indexPath.row == 0 ? (UIRectCornerTopLeft | UIRectCornerTopRight) :
        (indexPath.row == self.filteredEntries.count - 1 ? (UIRectCornerBottomLeft | UIRectCornerBottomRight) : 0));
    cell.contentView.layer.cornerRadius = corners ? 18.0 : 0.0;
    if (@available(iOS 11.0, *)) {
        CACornerMask mask = 0;
        if (corners & UIRectCornerTopLeft) mask |= kCALayerMinXMinYCorner;
        if (corners & UIRectCornerTopRight) mask |= kCALayerMaxXMinYCorner;
        if (corners & UIRectCornerBottomLeft) mask |= kCALayerMinXMaxYCorner;
        if (corners & UIRectCornerBottomRight) mask |= kCALayerMaxXMaxYCorner;
        cell.contentView.layer.maskedCorners = mask;
    }
    cell.separatorView.hidden = indexPath.row == self.filteredEntries.count - 1;
    __weak typeof(self) weakSelf = self;
    cell.openHandler = ^(NSDictionary *selected) {
        LCASAppDetailViewController *detail = [LCASAppDetailViewController new];
        detail.app = selected;
        detail.sourceURL = url;
        [weakSelf.navigationController pushViewController:detail animated:YES];
    };
    cell.installHandler = ^(NSDictionary *selected) {
        NSURL *downloadURL = LCASResolveURL(LCASString(LCASLatestVersion(selected)[@"downloadURL"]), url);
        if (downloadURL) LCASBeginIPAInstall(downloadURL);
    };
    return cell;
}
@end

@implementation LCAppStoreSourcesViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    // The large in-content heading is the only title at the top. The compact
    // navigation title appears only after that heading scrolls away.
    self.title = @"";
    self.navigationItem.title = @"";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.searchText = @"";
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = LCASL(@"Search");
    self.searchController.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchController.searchBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.definesPresentationContext = YES;
    self.sourceURLs = [NSMutableArray array];
    self.sourceData = [NSMutableDictionary dictionary];
    self.loadingURLs = [NSMutableSet set];

    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addSource)],
        [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.clockwise"] style:UIBarButtonItemStylePlain target:self action:@selector(refreshAll)]
    ];

    // Keep the search field pinned above the independently scrolling source
    // content. Its bar remains transparent so the field keeps the lightweight,
    // floating appearance instead of creating a fixed full-width background.
    UISearchBar *sourceSearchBar = self.searchController.searchBar;
    sourceSearchBar.backgroundColor = UIColor.clearColor;
    [sourceSearchBar setBackgroundImage:[UIImage new]];
    if (@available(iOS 13.0, *)) {
        UITextField *searchField = sourceSearchBar.searchTextField;
        searchField.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        searchField.layer.cornerRadius = 11.0;
        searchField.layer.cornerCurve = kCACornerCurveContinuous;
        searchField.clipsToBounds = YES;
        searchField.layer.borderWidth = 0.0;
    }
    [self.view addSubview:sourceSearchBar];

    self.scrollView = [UIScrollView new];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.alwaysBounceVertical = YES;
    // The Sources home page is vertically scrollable. Locking its dominant
    // axis prevents horizontal drift from competing with source-card swipes.
    self.scrollView.directionalLockEnabled = YES;
    self.scrollView.alwaysBounceHorizontal = NO;
    self.scrollView.showsHorizontalScrollIndicator = NO;
    self.scrollView.delegate = self;
    [self.view addSubview:self.scrollView];

    self.contentStack = [UIStackView new];
    self.contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.contentStack.axis = UILayoutConstraintAxisVertical;
    self.contentStack.spacing = 14;
    [self.scrollView addSubview:self.contentStack];

    [NSLayoutConstraint activateConstraints:@[
        [sourceSearchBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [sourceSearchBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [sourceSearchBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:2],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scrollView.topAnchor constraintEqualToAnchor:sourceSearchBar.bottomAnchor constant:4],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.contentStack.leadingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.leadingAnchor constant:16],
        [self.contentStack.trailingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.trailingAnchor constant:-16],
        [self.contentStack.topAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor constant:18],
        [self.contentStack.bottomAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor constant:-24],
        [self.contentStack.widthAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.widthAnchor constant:-32]
    ]];

    self.refreshControl = [UIRefreshControl new];
    [self.refreshControl addTarget:self action:@selector(refreshAll) forControlEvents:UIControlEventValueChanged];
    self.scrollView.refreshControl = self.refreshControl;

    [self loadStoredSources];
    [self renderSources];
    for (NSString *url in self.sourceURLs) {
        [self loadSource:url forceRefresh:NO];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self loadStoredSources];
    for (NSString *url in self.sourceURLs) {
        if (!self.sourceData[url] && ![self.loadingURLs containsObject:url]) [self loadSource:url forceRefresh:NO];
    }
    [self renderSources];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    self.searchText = searchController.searchBar.text ?: @"";
    [self renderSources];
}

- (void)loadStoredSources {
    NSArray *stored = [[NSUserDefaults standardUserDefaults] arrayForKey:LCASDefaultsKey];
    if ([stored isKindOfClass:NSArray.class]) {
        for (id value in stored) {
            if (![value isKindOfClass:NSString.class]) continue;
            NSString *candidate = [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            NSURL *validatedURL = LCASResolveURL(candidate, nil);
            NSString *normalized = validatedURL.absoluteString;
            if (normalized.length && ![self.sourceURLs containsObject:normalized]) [self.sourceURLs addObject:normalized];
        }
    }
    for (NSString *url in self.sourceURLs) {
        NSDictionary *cached = [self cachedSourceForURL:url];
        if ([cached isKindOfClass:NSDictionary.class]) self.sourceData[url] = cached;
    }
    // Persist only validated URLs so malformed legacy entries are not retried at every launch.
    [self persistSources];
}

- (void)persistSources {
    if (![self.sourceURLs isKindOfClass:NSMutableArray.class]) return;
    [[NSUserDefaults standardUserDefaults] setObject:[self.sourceURLs copy] forKey:LCASDefaultsKey];
}

- (NSString *)cachePathForURL:(NSString *)url {
    if (![url isKindOfClass:NSString.class] || url.length == 0) return nil;
    NSData *input = [url dataUsingEncoding:NSUTF8StringEncoding];
    if (!input.length || input.length > UINT32_MAX) return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(input.bytes, (CC_LONG)input.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
    NSURL *caches = [[NSFileManager defaultManager] URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    if (!caches) return nil;
    NSURL *directory = [caches URLByAppendingPathComponent:LCASCacheDirectory isDirectory:YES];
    NSError *directoryError = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:&directoryError] && directoryError) {
        NSLog(@"[LC-AppStore-Sources] cache directory creation failed: %@", directoryError.localizedDescription);
        return nil;
    }
    return [[directory URLByAppendingPathComponent:[hex stringByAppendingString:@".json"]] path];
}

- (NSDictionary *)cachedSourceForURL:(NSString *)url {
    NSString *path = [self cachePathForURL:url];
    if (!path) return nil;
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data.length || data.length > 20 * 1024 * 1024) return nil;
    if (!data) return nil;
    @try {
        id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        return [object isKindOfClass:NSDictionary.class] ? object : nil;
    } @catch (NSException *exception) {
        NSLog(@"[LC-AppStore-Sources] cached source JSON exception: %@", exception.reason);
        return nil;
    }
}

- (void)loadSource:(NSString *)url forceRefresh:(BOOL)force {
    if (![url isKindOfClass:NSString.class] || url.length == 0 ||
        ![self.loadingURLs isKindOfClass:NSMutableSet.class] ||
        ![self.sourceURLs containsObject:url]) return;
    if ([self.loadingURLs containsObject:url]) return;
    if (!force && self.sourceData[url]) [self renderSources];

    NSURL *sourceURL = LCASResolveURL(url, nil);
    if (!sourceURL) {
        NSLog(@"[LC-AppStore-Sources] refusing invalid source URL");
        return;
    }
    [self.loadingURLs addObject:url];
    [self renderSources];

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:sourceURL
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:25.0];
    request.HTTPMethod = @"GET";
    __weak typeof(self) weakSelf = self;
    NSURLSessionDownloadTask *task = [[NSURLSession sharedSession] downloadTaskWithRequest:request
        completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        NSDictionary *json = nil;
        NSData *data = nil;
        NSString *failure = error.localizedDescription;
        BOOL validHTTPResponse = [response isKindOfClass:NSHTTPURLResponse.class];
        NSInteger status = validHTTPResponse ? ((NSHTTPURLResponse *)response).statusCode : 0;
        if (!error && !validHTTPResponse) failure = @"Unexpected response type";
        if (!error && validHTTPResponse && (status < 200 || status >= 300))
            failure = [NSString stringWithFormat:@"HTTP %ld", (long)status];

        if (!error && validHTTPResponse && status >= 200 && status < 300 && location) {
            NSError *attributesError = nil;
            NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:location.path error:&attributesError];
            unsigned long long fileSize = [attributes[NSFileSize] unsignedLongLongValue];
            long long expectedSize = response.expectedContentLength;
            if (expectedSize > 20 * 1024 * 1024 || fileSize > 20ULL * 1024ULL * 1024ULL) {
                failure = @"Source JSON exceeds 20 MB";
            } else if (attributesError || fileSize == 0) {
                failure = attributesError.localizedDescription ?: @"Empty source response";
            } else {
                NSError *readError = nil;
                data = [NSData dataWithContentsOfURL:location options:NSDataReadingMappedIfSafe error:&readError];
                if (!data) failure = readError.localizedDescription ?: @"Unable to read source response";
                else {
                    @try {
                        NSError *parseError = nil;
                        id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:&parseError];
                        if ([object isKindOfClass:NSDictionary.class] &&
                            [object[@"name"] isKindOfClass:NSString.class] &&
                            [object[@"name"] length] > 0) {
                            json = object;
                        } else {
                            failure = parseError.localizedDescription ?: @"Invalid source JSON";
                        }
                    } @catch (NSException *exception) {
                        failure = exception.reason ?: @"Source JSON parsing exception";
                    }
                }
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self.loadingURLs removeObject:url];
            if ([self.sourceURLs containsObject:url] && json) {
                self.sourceData[url] = json;
                [[NSNotificationCenter defaultCenter] postNotificationName:LCASSourceDataDidChangeNotification object:self userInfo:@{@"sourceData": [self.sourceData copy] ?: @{}}];
                NSString *cachePath = [self cachePathForURL:url];
                if (cachePath) [data writeToFile:cachePath options:NSDataWritingAtomic error:nil];
            }
            [self renderSources];
            if (failure && !self.sourceData[url] && [self.sourceURLs containsObject:url]) {
                NSLog(@"[LC-AppStore-Sources] source load failed %@: %@", url, failure);
            }
            if (self.loadingURLs.count == 0) [self.refreshControl endRefreshing];
        });
    }];
    [task resume];
}


- (UIView *)sourceRowForCard:(LCASSourceCard *)card url:(NSString *)url {
    UIView *container = [UIView new];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    container.clipsToBounds = YES;
    container.layer.cornerRadius = 0.0;
    container.layer.cornerCurve = kCACornerCurveContinuous;
    UIButton *update = [UIButton buttonWithType:UIButtonTypeSystem];
    [update setTitle:LCASL(@"Update") forState:UIControlStateNormal];
    update.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    [update setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    update.backgroundColor = UIColor.systemBlueColor;
    update.translatesAutoresizingMaskIntoConstraints = NO;
    [update addTarget:self action:@selector(refreshSwipeSource:) forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(update, @selector(refreshSwipeSource:), url, OBJC_ASSOCIATION_COPY_NONATOMIC);
    UIButton *remove = [UIButton buttonWithType:UIButtonTypeSystem];
    [remove setTitle:LCASL(@"Delete") forState:UIControlStateNormal];
    remove.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    [remove setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    remove.backgroundColor = UIColor.systemRedColor;
    remove.translatesAutoresizingMaskIntoConstraints = NO;
    [remove addTarget:self action:@selector(deleteSwipeSource:) forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(remove, @selector(deleteSwipeSource:), url, OBJC_ASSOCIATION_COPY_NONATOMIC);
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.layer.cornerRadius = 0.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 0.0;
    card.clipsToBounds = YES;
    if ([self.openSwipeSourceURL isEqualToString:url]) {
        card.transform = CGAffineTransformMakeTranslation(-136, 0);
        if (@available(iOS 11.0, *)) card.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMinXMaxYCorner;
    } else if (@available(iOS 11.0, *)) {
        card.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    }
    [container addSubview:update];
    [container addSubview:remove];
    [container addSubview:card];
    UIView *divider = [UIView new];
    divider.translatesAutoresizingMaskIntoConstraints = NO;
    divider.backgroundColor = UIColor.separatorColor;
    [container addSubview:divider];
    objc_setAssociatedObject(container, @selector(sourceRowForCard:url:), divider, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [NSLayoutConstraint activateConstraints:@[
        [container.heightAnchor constraintEqualToConstant:84],
        [update.trailingAnchor constraintEqualToAnchor:remove.leadingAnchor],
        [update.topAnchor constraintEqualToAnchor:container.topAnchor],
        [update.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
        [update.widthAnchor constraintEqualToConstant:68],
        [remove.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [remove.topAnchor constraintEqualToAnchor:container.topAnchor],
        [remove.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
        [remove.widthAnchor constraintEqualToConstant:68],
        [card.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [card.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [card.topAnchor constraintEqualToAnchor:container.topAnchor],
        [card.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
        [divider.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16],
        [divider.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-16],
        [divider.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
        [divider.heightAnchor constraintEqualToConstant:0.5]
    ]];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleSourceCardPan:)];
    pan.delegate = self;
    pan.minimumNumberOfTouches = 1;
    pan.maximumNumberOfTouches = 1;
    // Once a horizontal swipe is recognized, cancel the card's pending tap.
    // A normal tap never recognizes this pan and still opens the source.
    pan.cancelsTouchesInView = YES;
    [card addGestureRecognizer:pan];
    objc_setAssociatedObject(pan, @selector(handleSourceCardPan:), container, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return container;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (![gestureRecognizer isKindOfClass:UIPanGestureRecognizer.class]) return YES;
    UIPanGestureRecognizer *pan = (UIPanGestureRecognizer *)gestureRecognizer;
    if (![pan.view isKindOfClass:LCASSourceCard.class]) return YES;

    CGPoint velocity = [pan velocityInView:pan.view];
    CGFloat horizontal = fabs(velocity.x);
    CGFloat vertical = fabs(velocity.y);
    if (horizontal <= vertical * 1.25) return NO;

    // Explicitly invalidate the UIControl tap as soon as a horizontal drag
    // wins. UIGestureRecognizer cancellation alone is not sufficient on all
    // UIKit touch-arbitration paths (notably a right swipe on a closed card).
    if ([pan.view isKindOfClass:LCASSourceCard.class]) {
        ((LCASSourceCard *)pan.view).suppressNextTap = YES;
    }

    // Recognize horizontal pans in BOTH directions. A rightward swipe on a
    // closed card must still be consumed by this recognizer; otherwise UIKit
    // can interpret the end of that swipe as the card button's tap and push
    // the source detail page. The pan handler clamps a closed card at zero,
    // so right swipes remain visually inert while never triggering a tap.
    // On an open card, the same rightward pan closes the revealed menu.
    return YES;
}

- (void)handleSourceCardPan:(UIPanGestureRecognizer *)pan {
    UIView *container = objc_getAssociatedObject(pan, @selector(handleSourceCardPan:));
    UIView *card = pan.view;
    if (!container || !card) return;
    if (pan.state == UIGestureRecognizerStateBegan) {
        if (self.activeSwipeCard && self.activeSwipeCard != card) {
            LCASSourceCard *previous = self.activeSwipeCard;
            [UIView animateWithDuration:0.18 animations:^{ previous.transform = CGAffineTransformIdentity; }];
        }
        self.activeSwipeCard = (LCASSourceCard *)card;
        CGFloat startOffset = card.transform.tx;
        objc_setAssociatedObject(pan, &LCASSwipeStartOffsetAssociationKey, @(startOffset), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (startOffset < -1.0) self.openSwipeSourceURL = ((LCASSourceCard *)card).sourceURL;
    }
    CGFloat startOffset = [objc_getAssociatedObject(pan, &LCASSwipeStartOffsetAssociationKey) doubleValue];
    CGFloat translation = [pan translationInView:container].x;
    CGFloat proposedOffset = MIN(0, MAX(-136, startOffset + translation));
    if (pan.state == UIGestureRecognizerStateChanged) {
        card.transform = CGAffineTransformMakeTranslation(proposedOffset, 0);
        if (@available(iOS 11.0, *)) {
            card.layer.maskedCorners = proposedOffset < -1.0
                ? (kCALayerMinXMinYCorner | kCALayerMinXMaxYCorner)
                : (kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner);
        }
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        // Base the snap decision on the card's original position plus this
        // gesture. A left swipe on an already-open card must keep it open;
        // only a rightward gesture should move it back toward zero.
        CGFloat projectedOffset = proposedOffset + [pan velocityInView:container].x * 0.12;
        CGFloat offset = projectedOffset < -68.0 ? -136.0 : 0.0;
        self.openSwipeSourceURL = offset ? ((LCASSourceCard *)card).sourceURL : nil;
        if (@available(iOS 11.0, *)) {
            card.layer.maskedCorners = offset
                ? (kCALayerMinXMinYCorner | kCALayerMinXMaxYCorner)
                : (kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner);
        }
        if (!offset) self.activeSwipeCard = nil;
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            card.transform = CGAffineTransformMakeTranslation(offset, 0);
        } completion:nil];
        objc_setAssociatedObject(pan, &LCASSwipeStartOffsetAssociationKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
- (void)refreshSwipeSource:(UIButton *)sender {
    NSString *url = objc_getAssociatedObject(sender, @selector(refreshSwipeSource:));
    if (url.length) [self loadSource:url forceRefresh:YES];
}
- (void)deleteSwipeSource:(UIButton *)sender {
    NSString *url = objc_getAssociatedObject(sender, @selector(deleteSwipeSource:));
    if (!url.length) return;
    NSString *name = LCASString(self.sourceData[url][@"name"]) ?: url;
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:LCASL(@"ConfirmDelete") message:name preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:LCASL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [confirm addAction:[UIAlertAction actionWithTitle:LCASL(@"Remove") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { [self removeSource:url]; }]];
    [self presentViewController:confirm animated:YES completion:nil];
}

- (void)sourceCardTapped:(LCASSourceCard *)card {
    if (![card isKindOfClass:LCASSourceCard.class]) return;
    if (card.suppressNextTap) {
        card.suppressNextTap = NO;
        return;
    }
    if (card.transform.tx < -1.0) {
        self.openSwipeSourceURL = nil;
        if (self.activeSwipeCard == card) self.activeSwipeCard = nil;
        if (@available(iOS 11.0, *)) card.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{ card.transform = CGAffineTransformIdentity; } completion:nil];
        return;
    }
    [self openSource:card];
}

- (void)openSource:(LCASSourceCard *)card {
    self.openSwipeSourceURL = nil;
    self.activeSwipeCard = nil;
    NSString *url = card.sourceURL;
    if (!url.length) return;
    LCASSourceDetailViewController *detail = [LCASSourceDetailViewController new];
    detail.sourceURL = url;
    detail.source = self.sourceData[url] ?: @{@"name": card.nameLabel.text ?: @"Source", @"apps": @[]};
    detail.searchText = self.searchText ?: @"";
    __weak typeof(self) weakSelf = self;
    detail.refreshHandler = ^{ [weakSelf loadSource:url forceRefresh:YES]; };
    detail.removeHandler = ^{ [weakSelf removeSource:url]; };
    [self.navigationController pushViewController:detail animated:YES];
}


- (void)openAppFromSearch:(NSDictionary *)context {
    if (![context isKindOfClass:NSDictionary.class] || ![context[@"app"] isKindOfClass:NSDictionary.class]) return;
    LCASAppDetailViewController *detail = [LCASAppDetailViewController new];
    detail.app = context[@"app"];
    detail.sourceURL = context[@"url"];
    [self.navigationController pushViewController:detail animated:YES];
}
- (void)installSearchApp:(UIButton *)sender {
    if (![sender isKindOfClass:UIButton.class]) return;
    NSDictionary *context = objc_getAssociatedObject(sender, @selector(installSearchApp:));
    if (![context isKindOfClass:NSDictionary.class] || ![context[@"app"] isKindOfClass:NSDictionary.class]) return;
    NSDictionary *app = context[@"app"];
    NSString *sourceURL = context[@"url"];
    NSDictionary *latest = LCASLatestVersion(app);
    NSURL *downloadURL = LCASResolveURL(LCASString(latest[@"downloadURL"]), sourceURL);
    if (!downloadURL) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:LCASL(@"Unavailable") message:LCASL(@"InvalidDownload") preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:LCASL(@"OK") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    Class helper = objc_getClass(@"LCUITweakHelper");
    SEL selectTab = NSSelectorFromString(@"selectTab:");
    if (helper && [helper respondsToSelector:selectTab]) ((BOOL (*)(id, SEL, id))objc_msgSend)(helper, selectTab, @"apps");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"InstallAppNotification" object:@{@ "url": downloadURL}];
    });
}
- (UIView *)searchAppRow:(NSDictionary *)app sourceURL:(NSString *)url {
    // Reuse the exact row component used by the source-detail list so both
    // entry points stay visually and behaviorally identical.
    LCASAppRowCell *cell = [[LCASAppRowCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.translatesAutoresizingMaskIntoConstraints = NO;
    [cell configureWithApp:app sourceURL:url];
    [cell.heightAnchor constraintEqualToConstant:92.0].active = YES;

    __weak typeof(self) weakSelf = self;
    cell.openHandler = ^(NSDictionary *selectedApp) {
        LCASAppDetailViewController *detail = [LCASAppDetailViewController new];
        detail.app = selectedApp;
        detail.sourceURL = url;
        [weakSelf.navigationController pushViewController:detail animated:YES];
    };
    cell.installHandler = ^(NSDictionary *selectedApp) {
        NSDictionary *latest = LCASLatestVersion(selectedApp);
        NSURL *downloadURL = LCASResolveURL(LCASString(latest[@"downloadURL"]), url);
        if (!downloadURL) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:LCASL(@"Unavailable") message:LCASL(@"InvalidDownload") preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:LCASL(@"OK") style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf presentViewController:alert animated:YES completion:nil];
            return;
        }
        Class helper = objc_getClass("LCUITweakHelper");
        SEL selectTab = NSSelectorFromString(@"selectTab:");
        if (helper && [helper respondsToSelector:selectTab]) {
            ((BOOL (*)(id, SEL, id))objc_msgSend)(helper, selectTab, @"apps");
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:@"InstallAppNotification" object:@{@ "url": downloadURL}];
        });
    };
    return cell;
}
- (void)openSearchAppRow:(UIControl *)sender {
    [self openAppFromSearch:objc_getAssociatedObject(sender, @selector(openSearchAppRow:))];
}

- (void)openAppUpdates {
    LCASAppUpdatesViewController *controller = [LCASAppUpdatesViewController new];
    controller.sourceData = [self.sourceData copy] ?: @{};
    [self.navigationController pushViewController:controller animated:YES];
}
- (void)openAllApps {
    LCASAllAppsViewController *controller = [LCASAllAppsViewController new];
    controller.sourceData = [self.sourceData copy] ?: @{};
    [self.navigationController pushViewController:controller animated:YES];
}
- (void)refreshAll {
    if (self.sourceURLs.count == 0) {
        [self.refreshControl endRefreshing];
        [self renderSources];
        return;
    }
    for (NSString *url in self.sourceURLs) [self loadSource:url forceRefresh:YES];
}

- (void)addSource {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:LCASL(@"AddSource") message:LCASL(@"AddMessage") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"https://example.com/source.json";
        field.keyboardType = UIKeyboardTypeURL;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:LCASL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:LCASL(@"Add") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *value = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!value.length) return;
        if (![value containsString:@"://"]) value = [@"https://" stringByAppendingString:value];
        NSURL *url = LCASResolveURL(value, nil);
        if (!url) {
            UIAlertController *invalid = [UIAlertController alertControllerWithTitle:LCASL(@"Unavailable") message:LCASL(@"AddMessage") preferredStyle:UIAlertControllerStyleAlert];
            [invalid addAction:[UIAlertAction actionWithTitle:LCASL(@"OK") style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf presentViewController:invalid animated:YES completion:nil];
            return;
        }
        if (!weakSelf) return;
        NSString *normalized = url.absoluteString;
        if ([weakSelf.sourceURLs containsObject:normalized]) return;
        [weakSelf.sourceURLs addObject:normalized];
        [weakSelf persistSources];
        [weakSelf renderSources];
        [weakSelf loadSource:normalized forceRefresh:YES];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)removeSource:(NSString *)url {
    if (![url isKindOfClass:NSString.class] || url.length == 0 || !self.sourceURLs) return;
    [self.sourceURLs removeObject:url];
    [self.sourceData removeObjectForKey:url];
    [self persistSources];
    NSString *cachePath = [self cachePathForURL:url];
    if (cachePath.length) [[NSFileManager defaultManager] removeItemAtPath:cachePath error:nil];
    self.openSwipeSourceURL = nil;
    self.activeSwipeCard = nil;
    [self renderSources];
}

- (void)showActionsForSource:(NSString *)url {
    NSDictionary *source = self.sourceData[url];
    NSString *name = LCASString(source[@"name"]) ?: url;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:name message:url preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:LCASL(@"Update") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { [self loadSource:url forceRefresh:YES]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LCASL(@"RemoveSource") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        UIAlertController *confirm = [UIAlertController alertControllerWithTitle:LCASL(@"ConfirmDelete") message:name preferredStyle:UIAlertControllerStyleAlert];
        [confirm addAction:[UIAlertAction actionWithTitle:LCASL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
        [confirm addAction:[UIAlertAction actionWithTitle:LCASL(@"Remove") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { [self removeSource:url]; }]];
        [self presentViewController:confirm animated:YES completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:LCASL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItems.firstObject;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView != self.scrollView || !self.yourSourcesHeadingLabel) return;
    // Show the compact title only after the in-content heading has moved
    // above the navigation bar boundary. Hide it again when scrolling up.
    CGRect headingRect = [self.yourSourcesHeadingLabel convertRect:self.yourSourcesHeadingLabel.bounds toView:self.view];
    // Handoff at the navigation bar title line. Once the in-content heading
    // reaches that vertical position, hide it and show the compact title.
    // Reverse the handoff when the user scrolls back toward the top.
    UINavigationBar *navigationBar = self.navigationController.navigationBar;
    CGFloat titleLineY = CGRectGetMidY([navigationBar convertRect:navigationBar.bounds toView:self.view]);
    BOOL headingReachedTitleLine = CGRectGetMidY(headingRect) <= titleLineY;
    self.yourSourcesHeadingLabel.alpha = headingReachedTitleLine ? 0.0 : 1.0;
    NSString *desiredTitle = headingReachedTitleLine ? LCASL(@"YourSources") : @"";
    if (![self.navigationItem.title isEqualToString:desiredTitle]) {
        self.navigationItem.title = desiredTitle;
    }
}

- (void)renderSources {
    if (!self.contentStack || !self.sourceURLs || !self.sourceData) return;
    for (UIView *view in self.contentStack.arrangedSubviews) {
        [self.contentStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }

    self.yourSourcesHeadingLabel = [UILabel new];
    self.yourSourcesHeadingLabel.text = LCASL(@"YourSources");
    UIFont *largeTitleFont = [UIFont preferredFontForTextStyle:UIFontTextStyleLargeTitle];
    self.yourSourcesHeadingLabel.font = [UIFont systemFontOfSize:largeTitleFont.pointSize weight:UIFontWeightBold];
    self.yourSourcesHeadingLabel.textColor = UIColor.labelColor;
    [self.contentStack addArrangedSubview:self.yourSourcesHeadingLabel];

    UILabel *description = [UILabel new];
    description.text = LCASL(@"Intro");
    description.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    description.textColor = UIColor.secondaryLabelColor;
    [self.contentStack addArrangedSubview:description];

    self.summaryLabel = [UILabel new];
    self.summaryLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.summaryLabel.textColor = UIColor.tertiaryLabelColor;
    self.summaryLabel.text = [NSString stringWithFormat:@"%@ · %lu", LCASL(@"Sources"), (unsigned long)self.sourceURLs.count];

    [self.contentStack addArrangedSubview:self.summaryLabel];
    UIControl *updatesButton = [UIControl new];
    updatesButton.translatesAutoresizingMaskIntoConstraints = NO;
    updatesButton.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    updatesButton.layer.cornerRadius = 16.0;
    updatesButton.layer.cornerCurve = kCACornerCurveContinuous;
    updatesButton.accessibilityTraits = UIAccessibilityTraitButton;
    updatesButton.accessibilityLabel = LCASL(@"AppUpdates");
    UIImageView *updatesIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down.circle.fill"]];
    updatesIcon.translatesAutoresizingMaskIntoConstraints = NO;
    updatesIcon.tintColor = UIColor.systemBlueColor;
    updatesIcon.contentMode = UIViewContentModeScaleAspectFit;
    UILabel *updatesName = [UILabel new];
    updatesName.translatesAutoresizingMaskIntoConstraints = NO;
    updatesName.text = LCASL(@"AppUpdates");
    updatesName.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    updatesName.textColor = UIColor.labelColor;
    UILabel *updatesHint = [UILabel new];
    updatesHint.translatesAutoresizingMaskIntoConstraints = NO;
    updatesHint.text = LCASL(@"AppUpdatesHint");
    updatesHint.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    updatesHint.textColor = UIColor.secondaryLabelColor;
    UIImageView *updatesChevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    updatesChevron.translatesAutoresizingMaskIntoConstraints = NO;
    updatesChevron.tintColor = UIColor.tertiaryLabelColor;
    UIStackView *updatesLabels = [[UIStackView alloc] initWithArrangedSubviews:@[updatesName, updatesHint]];
    updatesLabels.translatesAutoresizingMaskIntoConstraints = NO;
    updatesLabels.axis = UILayoutConstraintAxisVertical;
    updatesLabels.spacing = 4;
    updatesLabels.userInteractionEnabled = NO;
    updatesIcon.userInteractionEnabled = NO;
    updatesChevron.userInteractionEnabled = NO;
    [updatesButton addSubview:updatesIcon];
    [updatesButton addSubview:updatesLabels];
    [updatesButton addSubview:updatesChevron];
    [NSLayoutConstraint activateConstraints:@[
        [updatesIcon.leadingAnchor constraintEqualToAnchor:updatesButton.leadingAnchor constant:16],
        [updatesIcon.centerYAnchor constraintEqualToAnchor:updatesButton.centerYAnchor],
        [updatesIcon.widthAnchor constraintEqualToConstant:30],
        [updatesIcon.heightAnchor constraintEqualToConstant:30],
        [updatesLabels.leadingAnchor constraintEqualToAnchor:updatesIcon.trailingAnchor constant:12],
        [updatesLabels.trailingAnchor constraintLessThanOrEqualToAnchor:updatesChevron.leadingAnchor constant:-10],
        [updatesLabels.centerYAnchor constraintEqualToAnchor:updatesButton.centerYAnchor],
        [updatesChevron.trailingAnchor constraintEqualToAnchor:updatesButton.trailingAnchor constant:-16],
        [updatesChevron.centerYAnchor constraintEqualToAnchor:updatesButton.centerYAnchor],
        [updatesChevron.widthAnchor constraintEqualToConstant:10],
        [updatesChevron.heightAnchor constraintEqualToConstant:16],
        [updatesButton.heightAnchor constraintEqualToConstant:72]
    ]];
    [updatesButton addTarget:self action:@selector(openAppUpdates) forControlEvents:UIControlEventTouchUpInside];
    [self.contentStack addArrangedSubview:updatesButton];
    UIControl *allAppsButton = [UIControl new];
    allAppsButton.translatesAutoresizingMaskIntoConstraints = NO;
    allAppsButton.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    allAppsButton.layer.cornerRadius = 16.0;
    allAppsButton.layer.cornerCurve = kCACornerCurveContinuous;
    allAppsButton.accessibilityTraits = UIAccessibilityTraitButton;
    allAppsButton.accessibilityLabel = LCASL(@"AllApps");
    UIImageView *allAppsIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"square.grid.2x2.fill"]];
    allAppsIcon.translatesAutoresizingMaskIntoConstraints = NO;
    allAppsIcon.tintColor = UIColor.systemBlueColor;
    UILabel *allAppsName = [UILabel new];
    allAppsName.translatesAutoresizingMaskIntoConstraints = NO;
    allAppsName.text = LCASL(@"AllApps");
    allAppsName.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    allAppsName.textColor = UIColor.labelColor;
    UILabel *allAppsHint = [UILabel new];
    allAppsHint.translatesAutoresizingMaskIntoConstraints = NO;
    allAppsHint.text = LCASL(@"AllAppsHint");
    allAppsHint.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    allAppsHint.textColor = UIColor.secondaryLabelColor;
    UIImageView *allAppsChevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    allAppsChevron.translatesAutoresizingMaskIntoConstraints = NO;
    allAppsChevron.tintColor = UIColor.tertiaryLabelColor;
    UIStackView *allAppsLabels = [[UIStackView alloc] initWithArrangedSubviews:@[allAppsName, allAppsHint]];
    allAppsLabels.translatesAutoresizingMaskIntoConstraints = NO;
    allAppsLabels.axis = UILayoutConstraintAxisVertical;
    allAppsLabels.spacing = 4;
    allAppsLabels.userInteractionEnabled = NO;
    [allAppsButton addSubview:allAppsIcon];
    [allAppsButton addSubview:allAppsLabels];
    [allAppsButton addSubview:allAppsChevron];
    [NSLayoutConstraint activateConstraints:@[
        [allAppsIcon.leadingAnchor constraintEqualToAnchor:allAppsButton.leadingAnchor constant:16],
        [allAppsIcon.centerYAnchor constraintEqualToAnchor:allAppsButton.centerYAnchor],
        [allAppsIcon.widthAnchor constraintEqualToConstant:30],
        [allAppsIcon.heightAnchor constraintEqualToConstant:30],
        [allAppsLabels.leadingAnchor constraintEqualToAnchor:allAppsIcon.trailingAnchor constant:12],
        [allAppsLabels.trailingAnchor constraintLessThanOrEqualToAnchor:allAppsChevron.leadingAnchor constant:-10],
        [allAppsLabels.centerYAnchor constraintEqualToAnchor:allAppsButton.centerYAnchor],
        [allAppsChevron.trailingAnchor constraintEqualToAnchor:allAppsButton.trailingAnchor constant:-16],
        [allAppsChevron.centerYAnchor constraintEqualToAnchor:allAppsButton.centerYAnchor],
        [allAppsChevron.widthAnchor constraintEqualToConstant:10],
        [allAppsChevron.heightAnchor constraintEqualToConstant:16],
        [allAppsButton.heightAnchor constraintEqualToConstant:72]
    ]];
    [allAppsButton addTarget:self action:@selector(openAllApps) forControlEvents:UIControlEventTouchUpInside];
    [self.contentStack addArrangedSubview:allAppsButton];


    NSString *query = [self.searchText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString ?: @"";
    NSMutableArray *sourceMatches = [NSMutableArray array];
    NSMutableArray *appMatches = [NSMutableArray array];

    for (NSString *url in self.sourceURLs) {
        NSDictionary *data = self.sourceData[url] ?: @{};
        NSString *name = LCASString(data[@"name"]) ?: ([NSURL URLWithString:url].host ?: url);
        NSString *sourceSubtitle = LCASString(data[@"subtitle"]) ?: @"";
        NSString *sourceDescription = LCASString(data[@"description"]) ?: @"";
        BOOL sourceMatch = !query.length || [name.lowercaseString containsString:query] ||
            [url.lowercaseString containsString:query] ||
            [sourceSubtitle.lowercaseString containsString:query] ||
            [sourceDescription.lowercaseString containsString:query];
        if (sourceMatch) [sourceMatches addObject:@{@"url":url, @"data":data, @"name":name}];

        // The home page is a source browser. Do not enumerate or render every app
        // until the user enters a search query.
        if (query.length && appMatches.count < 40) {
            NSArray *apps = [data[@"apps"] isKindOfClass:NSArray.class] ? data[@"apps"] : @[];
            for (NSDictionary *app in apps) {
                if (![app isKindOfClass:NSDictionary.class]) continue;
                NSString *haystack = [[NSString stringWithFormat:@"%@ %@ %@ %@",
                    LCASString(app[@"name"]) ?: @"", LCASString(app[@"developerName"]) ?: @"",
                    LCASString(app[@"bundleIdentifier"]) ?: @"", LCASString(app[@"subtitle"]) ?: @""] lowercaseString];
                if ([haystack containsString:query]) {
                    [appMatches addObject:@{@"app":app, @"url":url}];
                    if (appMatches.count >= 40) break;
                }
            }
        }
    }

    if (self.sourceURLs.count == 0) {
        UIView *empty = [UIView new];
        empty.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        empty.layer.cornerRadius = 20;
        UIImageView *symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"shippingbox"]];
        symbol.tintColor = UIColor.secondaryLabelColor;
        symbol.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *title = [UILabel new];
        title.text = LCASL(@"NoSources");
        title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        title.textAlignment = NSTextAlignmentCenter;
        UILabel *detail = [UILabel new];
        detail.text = LCASL(@"AddHint");
        detail.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        detail.textColor = UIColor.secondaryLabelColor;
        detail.textAlignment = NSTextAlignmentCenter;
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[symbol, title, detail]];
        stack.axis = UILayoutConstraintAxisVertical;
        stack.alignment = UIStackViewAlignmentCenter;
        stack.spacing = 10;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [empty addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [symbol.widthAnchor constraintEqualToConstant:36], [symbol.heightAnchor constraintEqualToConstant:36],
            [stack.centerXAnchor constraintEqualToAnchor:empty.centerXAnchor],
            [stack.centerYAnchor constraintEqualToAnchor:empty.centerYAnchor],
            [empty.heightAnchor constraintEqualToConstant:190]
        ]];
        [self.contentStack addArrangedSubview:empty];
        return;
    }

    if (sourceMatches.count) {
        UILabel *section = [UILabel new];
        section.text = LCASL(@"Sources");
        section.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
        [self.contentStack addArrangedSubview:section];
        UIStackView *sourceGroup = [UIStackView new];
        sourceGroup.axis = UILayoutConstraintAxisVertical;
        sourceGroup.spacing = 0;
        sourceGroup.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        sourceGroup.layer.cornerRadius = 18.0;
        sourceGroup.layer.cornerCurve = kCACornerCurveContinuous;
        sourceGroup.clipsToBounds = YES;
        for (NSUInteger i = 0; i < sourceMatches.count; i++) {
            NSDictionary *entry = sourceMatches[i];
            NSString *url = entry[@"url"];
            NSDictionary *data = entry[@"data"];
            NSArray *apps = [data[@"apps"] isKindOfClass:NSArray.class] ? data[@"apps"] : @[];
            LCASSourceCard *card = [LCASSourceCard new];
            card.sourceURL = url;
            card.accessibilityTraits = UIAccessibilityTraitButton;
            card.accessibilityLabel = [NSString stringWithFormat:@"%@, %lu apps", entry[@"name"], (unsigned long)apps.count];
            [card addTarget:self action:@selector(sourceCardTapped:) forControlEvents:UIControlEventTouchUpInside];
            card.nameLabel.text = entry[@"name"];
            card.subtitleLabel.text = LCASString(data[@"subtitle"]) ?: LCASString(data[@"description"]) ?: url;
            card.metaLabel.text = [NSString stringWithFormat:LCASL(@"AppCount"), (unsigned long)apps.count];
            if ([self.loadingURLs containsObject:url]) [card.spinner startAnimating];
            LCASLoadImage(card.iconView, LCASString(data[@"iconURL"]), url, @"shippingbox");
            UIView *row = [self sourceRowForCard:card url:url];
            UIView *divider = objc_getAssociatedObject(row, @selector(sourceRowForCard:url:));
            if (i == sourceMatches.count - 1) divider.hidden = YES;
            [sourceGroup addArrangedSubview:row];
        }
        [self.contentStack addArrangedSubview:sourceGroup];
    }

    if (appMatches.count) {
        UILabel *section = [UILabel new];
        section.text = LCASL(@"Apps");
        section.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
        [self.contentStack addArrangedSubview:section];
        UIStackView *appGroup = [UIStackView new];
        appGroup.axis = UILayoutConstraintAxisVertical;
        appGroup.spacing = 0;
        appGroup.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        appGroup.layer.cornerRadius = 18.0;
        appGroup.layer.cornerCurve = kCACornerCurveContinuous;
        appGroup.clipsToBounds = YES;
        for (NSUInteger i = 0; i < appMatches.count; i++) {
            NSDictionary *entry = appMatches[i];
            LCASAppRowCell *cell = (LCASAppRowCell *)[self searchAppRow:entry[@"app"] sourceURL:entry[@"url"]];
            // The search page's contentStack already supplies the same 16pt
            // page gutter as the source detail table. Do not inset the row a
            // second time, or search results become visibly narrower.
            cell.rowHorizontalInset = 0.0;
            UIRectCorner corners = 0;
            if (appMatches.count == 1) corners = UIRectCornerAllCorners;
            else if (i == 0) corners = UIRectCornerTopLeft | UIRectCornerTopRight;
            else if (i == appMatches.count - 1) corners = UIRectCornerBottomLeft | UIRectCornerBottomRight;
            cell.contentView.layer.cornerRadius = corners ? 18.0 : 0.0;
            if (@available(iOS 11.0, *)) {
                CACornerMask mask = 0;
                if (corners & UIRectCornerTopLeft) mask |= kCALayerMinXMinYCorner;
                if (corners & UIRectCornerTopRight) mask |= kCALayerMaxXMinYCorner;
                if (corners & UIRectCornerBottomLeft) mask |= kCALayerMinXMaxYCorner;
                if (corners & UIRectCornerBottomRight) mask |= kCALayerMaxXMaxYCorner;
                cell.contentView.layer.maskedCorners = mask;
            }
            cell.separatorView.hidden = (i == appMatches.count - 1);
            [appGroup addArrangedSubview:cell];
        }
        [self.contentStack addArrangedSubview:appGroup];
    }

    if (query.length && sourceMatches.count == 0 && appMatches.count == 0) {
        UILabel *emptySearch = [UILabel new];
        emptySearch.text = LCASL(@"NoResults");
        emptySearch.textColor = UIColor.secondaryLabelColor;
        emptySearch.textAlignment = NSTextAlignmentCenter;
        emptySearch.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        emptySearch.numberOfLines = 0;
        [self.contentStack addArrangedSubview:emptySearch];
    }
}
@end

static void hookedRegisterTabBarItem(id self, SEL _cmd, LCSourceViewControllerBuilder builder, NSString *tag, NSString *tabBarText, NSString *tabBarSystemImage) {
    if (!originalRegisterTabBarItem) {
        NSLog(@"[LC-AppStore-Sources] ERROR: original tab registration IMP is unavailable");
        return;
    }
    if ([tag isEqualToString:@"sources"]) {
        NSLog(@"[LC-AppStore-Sources] intercepted Sources tab registration; original builder=%@", builder ? @"present" : @"nil");
        LCSourceViewControllerBuilder replacement = ^UIViewController *{
            NSLog(@"[LC-AppStore-Sources] App Store Sources controller created");
            return [[UINavigationController alloc] initWithRootViewController:[LCAppStoreSourcesViewController new]];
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
        SEL selector = NSSelectorFromString(@"registerTabBarItem:tag:tabBarText:tabBarSystemImage:");
        Method method = class_getClassMethod(helperClass, selector);
        if (!method) {
            NSLog(@"[LC-AppStore-Sources] ERROR: registration selector not found");
            return;
        }
        IMP currentIMP = method_getImplementation(method);
        if (currentIMP == (IMP)hookedRegisterTabBarItem) {
            NSLog(@"[LC-AppStore-Sources] Hook is already installed");
            return;
        }
        originalRegisterTabBarItem = (LCRegisterTabBarItemIMP)currentIMP;
        if (!originalRegisterTabBarItem) {
            NSLog(@"[LC-AppStore-Sources] ERROR: original registration IMP is null");
            return;
        }
        method_setImplementation(method, (IMP)hookedRegisterTabBarItem);
        NSLog(@"[LC-AppStore-Sources] Hook installed for LCUITweakHelper Sources registration");
    }
}
