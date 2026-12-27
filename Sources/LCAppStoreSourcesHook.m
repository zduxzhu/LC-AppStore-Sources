#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <CommonCrypto/CommonDigest.h>

typedef UIViewController * _Nonnull (^LCSourceViewControllerBuilder)(void);
typedef void (*LCRegisterTabBarItemIMP)(id, SEL, LCSourceViewControllerBuilder, NSString *, NSString *, NSString *);

static LCRegisterTabBarItemIMP originalRegisterTabBarItem = NULL;
static NSString * const LCASDefaultsKey = @"LCAltStoreSourceURLs";
static NSString * const LCASCacheDirectory = @"AltStoreSourceCache";

@interface LCASSourceCard : UIView
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *metaLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, copy) NSString *sourceURL;
@end

@implementation LCASSourceCard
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
        _subtitleLabel.numberOfLines = 2;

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

        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_iconView, labels, _spinner]];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.alignment = UIStackViewAlignmentCenter;
        row.spacing = 12;
        row.translatesAutoresizingMaskIntoConstraints = NO;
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

@interface LCAppStoreSourcesViewController : UIViewController
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *contentStack;
@property (nonatomic, strong) UILabel *summaryLabel;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@property (nonatomic, strong) NSMutableArray<NSString *> *sourceURLs;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary *> *sourceData;
@property (nonatomic, strong) NSMutableSet<NSString *> *loadingURLs;
@end

@implementation LCAppStoreSourcesViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Sources";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.sourceURLs = [NSMutableArray array];
    self.sourceData = [NSMutableDictionary dictionary];
    self.loadingURLs = [NSMutableSet set];

    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addSource)],
        [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.clockwise"] style:UIBarButtonItemStylePlain target:self action:@selector(refreshAll)]
    ];

    self.scrollView = [UIScrollView new];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:self.scrollView];

    self.contentStack = [UIStackView new];
    self.contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.contentStack.axis = UILayoutConstraintAxisVertical;
    self.contentStack.spacing = 14;
    [self.scrollView addSubview:self.contentStack];

    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scrollView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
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
    [self renderSources];
}

- (void)loadStoredSources {
    NSArray *stored = [[NSUserDefaults standardUserDefaults] arrayForKey:LCASDefaultsKey];
    if ([stored isKindOfClass:NSArray.class]) {
        for (id value in stored) {
            if ([value isKindOfClass:NSString.class] && [value length] > 0 && ![self.sourceURLs containsObject:value]) {
                [self.sourceURLs addObject:value];
            }
        }
    }
    for (NSString *url in self.sourceURLs) {
        NSDictionary *cached = [self cachedSourceForURL:url];
        if (cached) self.sourceData[url] = cached;
    }
}

- (void)persistSources {
    [[NSUserDefaults standardUserDefaults] setObject:self.sourceURLs forKey:LCASDefaultsKey];
}

- (NSString *)cachePathForURL:(NSString *)url {
    NSData *input = [url dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(input.bytes, (CC_LONG)input.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
    NSURL *caches = [[NSFileManager defaultManager] URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *directory = [caches URLByAppendingPathComponent:LCASCacheDirectory isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:nil];
    return [[directory URLByAppendingPathComponent:[hex stringByAppendingString:@".json"]] path];
}

- (NSDictionary *)cachedSourceForURL:(NSString *)url {
    NSData *data = [NSData dataWithContentsOfFile:[self cachePathForURL:url]];
    if (!data) return nil;
    id object = [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingFragmentsAllowed error:nil];
    return [object isKindOfClass:NSDictionary.class] ? object : nil;
}

- (void)loadSource:(NSString *)url forceRefresh:(BOOL)force {
    if ([self.loadingURLs containsObject:url]) return;
    if (!force && self.sourceData[url]) {
        [self renderSources];
        // Cached data is shown immediately; refresh it in the background.
    }
    NSURL *sourceURL = [NSURL URLWithString:url];
    if (!sourceURL || !sourceURL.scheme.length) return;
    [self.loadingURLs addObject:url];
    [self renderSources];

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:sourceURL completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSDictionary *json = nil;
        NSString *failure = error.localizedDescription;
        if (!error && [response isKindOfClass:NSHTTPURLResponse.class]) {
            NSInteger status = ((NSHTTPURLResponse *)response).statusCode;
            if (status < 200 || status >= 300) failure = [NSString stringWithFormat:@"HTTP %ld", (long)status];
        }
        if (!error && data) {
            id object = [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingFragmentsAllowed error:&error];
            if ([object isKindOfClass:NSDictionary.class] && [object[@"name"] isKindOfClass:NSString.class]) {
                json = object;
                [data writeToFile:[self cachePathForURL:url] options:NSDataWritingAtomic error:nil];
            } else if (!error) {
                failure = @"Invalid source JSON";
            } else {
                failure = error.localizedDescription;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.loadingURLs removeObject:url];
            if (json) self.sourceData[url] = json;
            [self renderSources];
            if (failure && !self.sourceData[url]) {
                NSLog(@"[LC-AppStore-Sources] source load failed %@: %@", url, failure);
            }
            if (self.loadingURLs.count == 0) [self.refreshControl endRefreshing];
        });
    }];
    [task resume];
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
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Add Source" message:@"Enter an AltStore source URL." preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"https://example.com/source.json";
        field.keyboardType = UIKeyboardTypeURL;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Add" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *value = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!value.length) return;
        if (![value containsString:@"://"]) value = [@"https://" stringByAppendingString:value];
        NSURL *url = [NSURL URLWithString:value];
        if (!url || !url.scheme.length) return;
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
    [self.sourceURLs removeObject:url];
    [self.sourceData removeObjectForKey:url];
    [self persistSources];
    [[NSFileManager defaultManager] removeItemAtPath:[self cachePathForURL:url] error:nil];
    [self renderSources];
}

- (void)showActionsForSource:(NSString *)url {
    NSDictionary *source = self.sourceData[url];
    NSString *name = [source[@"name"] isKindOfClass:NSString.class] ? source[@"name"] : url;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:name message:url preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Refresh" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { [self loadSource:url forceRefresh:YES]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Remove Source" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Remove Source?" message:name preferredStyle:UIAlertControllerStyleAlert];
        [confirm addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [confirm addAction:[UIAlertAction actionWithTitle:@"Remove" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { [self removeSource:url]; }]];
        [self presentViewController:confirm animated:YES completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItems.firstObject;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)renderSources {
    for (UIView *view in self.contentStack.arrangedSubviews) {
        [self.contentStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }

    UILabel *heading = [UILabel new];
    heading.text = @"Your Sources";
    heading.font = [UIFont preferredFontForTextStyle:UIFontTextStyleLargeTitle];
    heading.textColor = UIColor.labelColor;
    [self.contentStack addArrangedSubview:heading];

    UILabel *description = [UILabel new];
    description.text = @"Discover and manage apps from your trusted sources.";
    description.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    description.textColor = UIColor.secondaryLabelColor;
    [self.contentStack addArrangedSubview:description];

    self.summaryLabel = [UILabel new];
    self.summaryLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.summaryLabel.textColor = UIColor.tertiaryLabelColor;
    self.summaryLabel.text = [NSString stringWithFormat:@"%lu sources", (unsigned long)self.sourceURLs.count];
    [self.contentStack addArrangedSubview:self.summaryLabel];

    if (self.sourceURLs.count == 0) {
        UIView *empty = [UIView new];
        empty.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        empty.layer.cornerRadius = 20;
        UIImageView *symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"shippingbox"]];
        symbol.tintColor = UIColor.secondaryLabelColor;
        symbol.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *title = [UILabel new];
        title.text = @"No Sources Yet";
        title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        title.textAlignment = NSTextAlignmentCenter;
        UILabel *detail = [UILabel new];
        detail.text = @"Tap + to add an AltStore source.";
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

    for (NSString *url in self.sourceURLs) {
        NSDictionary *data = self.sourceData[url];
        NSString *name = [data[@"name"] isKindOfClass:NSString.class] ? data[@"name"] : ([NSURL URLWithString:url].host ?: url);
        NSString *subtitle = [data[@"subtitle"] isKindOfClass:NSString.class] ? data[@"subtitle"] : ([data[@"description"] isKindOfClass:NSString.class] ? data[@"description"] : url);
        NSArray *apps = [data[@"apps"] isKindOfClass:NSArray.class] ? data[@"apps"] : @[];

        LCASSourceCard *card = [LCASSourceCard new];
        card.sourceURL = url;
        card.nameLabel.text = name;
        card.subtitleLabel.text = subtitle;
        card.metaLabel.text = [NSString stringWithFormat:@"%lu apps  ·  %@", (unsigned long)apps.count, [NSURL URLWithString:url].host ?: @"Local source"];
        if ([self.loadingURLs containsObject:url]) [card.spinner startAnimating];

        NSString *iconString = [data[@"iconURL"] isKindOfClass:NSString.class] ? data[@"iconURL"] : nil;
        NSURL *iconURL = iconString.length ? [NSURL URLWithString:iconString relativeToURL:[NSURL URLWithString:url]] : nil;
        if (iconURL) {
            NSURLSessionDataTask *imageTask = [[NSURLSession sharedSession] dataTaskWithURL:iconURL completionHandler:^(NSData *imageData, NSURLResponse *response, NSError *error) {
                UIImage *image = imageData ? [UIImage imageWithData:imageData] : nil;
                if (image) dispatch_async(dispatch_get_main_queue(), ^{
                    if ([card.sourceURL isEqualToString:url]) card.iconView.image = image;
                });
            }];
            [imageTask resume];
        }

        UIButton *menu = [UIButton buttonWithType:UIButtonTypeSystem];
        [menu setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
        menu.tintColor = UIColor.secondaryLabelColor;
        menu.translatesAutoresizingMaskIntoConstraints = NO;
        [menu.widthAnchor constraintEqualToConstant:32].active = YES;
        [menu.heightAnchor constraintEqualToConstant:32].active = YES;
        [menu addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) { [self showActionsForSource:url]; }] forControlEvents:UIControlEventTouchUpInside];

        UIView *container = [UIView new];
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[card, menu]];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.alignment = UIStackViewAlignmentCenter;
        row.spacing = 8;
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [container addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [row.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
            [row.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
            [row.topAnchor constraintEqualToAnchor:container.topAnchor],
            [row.bottomAnchor constraintEqualToAnchor:container.bottomAnchor]
        ]];
        [self.contentStack addArrangedSubview:container];
    }
}
@end

static void hookedRegisterTabBarItem(id self, SEL _cmd, LCSourceViewControllerBuilder builder, NSString *tag, NSString *tabBarText, NSString *tabBarSystemImage) {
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
        originalRegisterTabBarItem = (LCRegisterTabBarItemIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)hookedRegisterTabBarItem);
        NSLog(@"[LC-AppStore-Sources] Hook installed for LCUITweakHelper Sources registration");
    }
}
