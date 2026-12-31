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
            @"en": @{@"Sources":@"Sources", @"YourSources":@"Your Sources", @"Intro":@"Discover and manage apps from your trusted sources.", @"Search":@"Search apps, developers, or bundle IDs", @"NoSources":@"No Sources Yet", @"AddHint":@"Tap + to add an AltStore source.", @"Apps":@"Apps", @"AddSource":@"Add Source", @"AddMessage":@"Enter an AltStore source URL.", @"Cancel":@"Cancel", @"Add":@"Add", @"Update":@"Update", @"Delete":@"Delete", @"RemoveSource":@"Remove Source", @"ConfirmDelete":@"Remove Source?", @"DeleteMessage":@"This source will be removed from your library.", @"Remove":@"Remove", @"Manage":@"Manage Source", @"NoResults":@"No apps or sources found", @"NoApps":@"This source does not contain any apps.", @"App":@"App", @"VersionUnavailable":@"Version unavailable", @"About":@"About This App", @"Screenshots":@"Screenshots", @"Get":@"GET", @"Unavailable":@"Unavailable", @"InvalidDownload":@"This app does not provide a valid download URL.", @"OK":@"OK", @"Beta":@"BETA", @"LocalSource":@"Local source", @"AppsSection":@"Apps  ·  %lu", @"AppCount":@"%lu apps", @"Size":@"Size", @"Category":@"Category", @"What'sNew":@"What's New", @"Source":@"Source", @"AppUpdates":@"App Updates", @"AppUpdatesHint":@"Updates available for your installed apps", @"AllApps":@"All Apps", @"AllAppsHint":@"Browse every app from your sources", @"SortName":@"Name", @"SortUpdated":@"Recently Updated", @"DownloadIPA":@"Download IPA", @"Updated":@"Updated", @"OlderVersions":@"Previous Versions", @"InstallVersion":@"Install", @"NoPreviousVersions":@"No previous versions are available.", @"Downloading":@"Preparing IPA…", @"NoUpdates":@"All your installed apps are up to date.", @"Recommended":@"Recommended Sources", @"RecommendedHint":@"Curated third-party sources · URLs and JSON are checked before adding", @"SearchSources":@"Search source name or URL", @"Checking":@"Checking…", @"Added":@"Added", @"AddRecommended":@"Add", @"SourceCheckTitle":@"Source Validation", @"InvalidSourceURL":@"Invalid source URL. Nothing was added.", @"NetworkFailure":@"Network request failed", @"InvalidResponse":@"Invalid server response", @"EmptyOrLargeSource":@"Source file is empty or exceeds 20 MB", @"InvalidSourceJSON":@"JSON does not match the AltStore source format", @"SourceAdded":@"Source validated and added to Your Sources.", @"ValidationFailed":@"Validation failed. Nothing was added.", @"UnknownError":@"Unknown error", @"AppTestersSubtitle":@"Apps and useful utilities", @"OwOSubtitle":@"Apps and plugins", @"DriftySubtitle":@"Modified apps and utilities", @"TTJBSubtitle":@"General app library"},
            @"zh": @{@"Sources":@"源", @"YourSources":@"我的源", @"Intro":@"浏览并管理来自可信源的应用。", @"Search":@"搜索应用、开发者或 Bundle ID", @"NoSources":@"还没有添加源", @"AddHint":@"点击右上角 + 添加 AltStore 源。", @"Apps":@"应用", @"AddSource":@"添加源", @"AddMessage":@"输入 AltStore 源地址。", @"Cancel":@"取消", @"Add":@"添加", @"Update":@"更新", @"Delete":@"删除", @"RemoveSource":@"删除源", @"ConfirmDelete":@"确定删除此源？", @"DeleteMessage":@"此源将从你的源列表中移除。", @"Remove":@"删除", @"Manage":@"管理源", @"NoResults":@"没有找到匹配的应用或源", @"NoApps":@"此源暂时没有提供应用。", @"App":@"应用", @"VersionUnavailable":@"版本信息不可用", @"About":@"应用介绍", @"Screenshots":@"截图", @"Get":@"获取", @"Unavailable":@"暂不可用", @"InvalidDownload":@"此应用没有提供有效的下载地址。", @"OK":@"好", @"Beta":@"测试版", @"LocalSource":@"本地源", @"AppsSection":@"应用  ·  %lu", @"AppCount":@"%lu 个应用", @"Size":@"大小", @"Category":@"分类", @"What'sNew":@"更新内容", @"Source":@"所属源", @"AppUpdates":@"应用更新", @"AppUpdatesHint":@"查看已安装应用可用的更新", @"AllApps":@"所有应用", @"AllAppsHint":@"浏览所有已添加源中的应用", @"SortName":@"按名称", @"SortUpdated":@"按更新时间", @"DownloadIPA":@"下载 IPA", @"Updated":@"更新时间", @"OlderVersions":@"历史版本", @"InstallVersion":@"安装", @"NoPreviousVersions":@"暂无可用的历史版本。", @"Downloading":@"正在准备 IPA…", @"NoUpdates":@"所有已安装应用均为最新版本。", @"Recommended":@"推荐源", @"RecommendedHint":@"精选第三方源 · 添加前自动检查链接和 JSON 格式", @"SearchSources":@"搜索源名称或链接", @"Checking":@"检查中…", @"Added":@"已添加", @"AddRecommended":@"添加", @"SourceCheckTitle":@"源链接检查", @"InvalidSourceURL":@"源地址格式无效，未添加。", @"NetworkFailure":@"网络请求失败", @"InvalidResponse":@"服务器响应无效", @"EmptyOrLargeSource":@"源文件为空或超过 20 MB", @"InvalidSourceJSON":@"JSON 不符合 AltStore 源格式", @"SourceAdded":@"源验证成功，已添加到「我的源」。", @"ValidationFailed":@"验证失败，未添加。", @"UnknownError":@"未知错误", @"AppTestersSubtitle":@"综合应用与实用工具", @"OwOSubtitle":@"应用与插件合集", @"DriftySubtitle":@"修改版应用与工具", @"TTJBSubtitle":@"综合应用库"}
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
    [download setTitle:LCASL(@"DownloadIPA") forState:UIControlStateNormal];
    [download setImage:[UIImage systemImageNamed:@"arrow.down.to.line"] forState:UIControlStateNormal];
    download.tintColor = UIColor.systemBlueColor;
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
    NSString *url = objc_getAssociatedObject(gesture, @selector(openScreenshot:));
    if (!url.length || !LCASResolveURL(url, self.sourceURL)) return;
    UIViewController *viewer = [UIViewController new];
    viewer.view.backgroundColor = UIColor.blackColor;
    UIImageView *imageView = [UIImageView new];
    imageView.translatesAutoresizingMaskIntoConstraints = NO;
    imageView.contentMode = UIViewContentModeScaleAspectFit;
    [viewer.view addSubview:imageView];
    [NSLayoutConstraint activateConstraints:@[
        [imageView.leadingAnchor constraintEqualToAnchor:viewer.view.leadingAnchor],
        [imageView.trailingAnchor constraintEqualToAnchor:viewer.view.trailingAnchor],
        [imageView.topAnchor constraintEqualToAnchor:viewer.view.topAnchor],
        [imageView.bottomAnchor constraintEqualToAnchor:viewer.view.bottomAnchor]
    ]];
    LCASLoadImage(imageView, url, self.sourceURL, @"photo");
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    close.tintColor = UIColor.whiteColor;
    [viewer.view addSubview:close];
    [NSLayoutConstraint activateConstraints:@[
        [close.topAnchor constraintEqualToAnchor:viewer.view.safeAreaLayoutGuide.topAnchor constant:12],
        [close.trailingAnchor constraintEqualToAnchor:viewer.view.trailingAnchor constant:-18],
        [close.widthAnchor constraintEqualToConstant:40],
        [close.heightAnchor constraintEqualToConstant:40]
    ]];
    [close addTarget:self action:@selector(closeScreenshotViewer) forControlEvents:UIControlEventTouchUpInside];
    viewer.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:viewer animated:YES completion:nil];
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

@interface LCASAllAppsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating>
@property (nonatomic, copy) NSDictionary *sourceData;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) UISegmentedControl *sortControl;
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
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = LCASL(@"Search");
    self.searchController.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchController.searchBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.definesPresentationContext = YES;
    [self.view addSubview:self.searchController.searchBar];
    self.sortControl = [[UISegmentedControl alloc] initWithItems:@[LCASL(@"SortName"), LCASL(@"SortUpdated")]];
    self.sortControl.translatesAutoresizingMaskIntoConstraints = NO;
    self.sortControl.selectedSegmentIndex = 1;
    [self.sortControl addTarget:self action:@selector(sortChanged:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.sortControl];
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
        [self.searchController.searchBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.searchController.searchBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.searchController.searchBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:4],
        [self.sortControl.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.sortControl.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.sortControl.topAnchor constraintEqualToAnchor:self.searchController.searchBar.bottomAnchor constant:6],
        [self.sortControl.heightAnchor constraintEqualToConstant:32],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.topAnchor constraintEqualToAnchor:self.sortControl.bottomAnchor constant:8],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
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
            self.isBuildingEntries = NO;
            [self applyFilter];
        });
    });
}
- (void)sortChanged:(UISegmentedControl *)sender {
    self.sortMode = sender.selectedSegmentIndex;
    [self applyFilter];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    self.searchText = searchController.searchBar.text ?: @"";
    if (!self.isBuildingEntries) [self applyFilter];
}
- (void)applyFilter {
    if (self.isBuildingEntries) return;
    NSUInteger generation = ++self.processingGeneration;
    NSArray<NSDictionary *> *entries = [self.allEntries copy] ?: @[];
    NSString *query = [self.searchText.lowercaseString copy] ?: @"";
    NSInteger sortMode = self.sortMode;
    // Debounce rapid keystrokes before doing a full scan of a potentially large catalogue.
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
                if (sortMode == 0) {
                    comparison = [nameA localizedCaseInsensitiveCompare:nameB];
                } else {
                    id dateA = a[@"date"], dateB = b[@"date"];
                    if (dateA != [NSNull null] && dateB != [NSNull null]) comparison = [dateB compare:dateA];
                    else if (dateA == [NSNull null] && dateB != [NSNull null]) comparison = NSOrderedDescending;
                    else if (dateA != [NSNull null] && dateB == [NSNull null]) comparison = NSOrderedAscending;
                }
                // Deterministic tie-breakers prevent rows from jumping between refreshes.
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
