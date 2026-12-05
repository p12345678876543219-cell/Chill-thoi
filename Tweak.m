#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <math.h>

#define VIDEO_FILE_NAME @"loop_video.mov"

static NSString *VideoPath(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:VIDEO_FILE_NAME];
}

@interface TweakController : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, strong) UIView *floatButton;
@property (nonatomic, strong) UIView *menu;
@property (nonatomic, strong) UIView *infoBox;
@property (nonatomic, strong) UIView *videoBox;
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) UILabel *batteryLabel;
@property (nonatomic, strong) UISwitch *infoSwitch;
@property (nonatomic, strong) UISwitch *videoSwitch;
@property (nonatomic, strong) UISlider *sizeSlider;
@property (nonatomic, strong) AVQueuePlayer *player;
@property (nonatomic, strong) AVPlayerLooper *looper;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) NSDateFormatter *formatter;
@property (nonatomic, assign) CGFloat videoAspect;
@property (nonatomic, assign) BOOL attached;
+ (instancetype)shared;
- (void)tryAttach;
@end

@implementation TweakController

+ (instancetype)shared {
    static TweakController *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        s = [TweakController new];
        s.videoAspect = 16.0 / 9.0;
        s.formatter = [NSDateFormatter new];
        s.formatter.dateFormat = @"HH:mm:ss";
    });
    return s;
}

#pragma mark - Window helpers

- (UIWindow *)keyWindow {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) return w;
        }
    }
    return nil;
}

- (UIViewController *)topViewController {
    UIViewController *vc = [self keyWindow].rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

- (UILabel *)labelWithFrame:(CGRect)f text:(NSString *)t size:(CGFloat)s bold:(BOOL)b {
    UILabel *l = [[UILabel alloc] initWithFrame:f];
    l.text = t;
    l.textColor = UIColor.whiteColor;
    l.font = b ? [UIFont boldSystemFontOfSize:s] : [UIFont systemFontOfSize:s];
    return l;
}

- (void)makeDraggable:(UIView *)v {
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [v addGestureRecognizer:pan];
}

- (void)handlePan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view;
    CGPoint t = [g translationInView:v.superview];
    v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    [g setTranslation:CGPointZero inView:v.superview];
}

#pragma mark - Attach UI

- (void)tryAttach {
    if (self.attached) return;
    UIWindow *win = [self keyWindow];
    if (!win) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self tryAttach]; });
        return;
    }
    self.attached = YES;
    [UIDevice currentDevice].batteryMonitoringEnabled = YES;

    [self buildInfoBox:win];
    [self buildVideoBox:win];
    [self buildMenu:win];
    [self buildFloatButton:win];   // add last so it stays on top

    self.timer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self
                                                selector:@selector(tick) userInfo:nil repeats:YES];
    [self tick];
}

- (void)buildFloatButton:(UIWindow *)win {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(win.bounds.size.width - 66, 110, 50, 50);
    b.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.6];
    b.layer.cornerRadius = 25;
    [b setTitle:@"👾" forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:26];
    [b addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];
    [self makeDraggable:b];
    [win addSubview:b];
    self.floatButton = b;
}

- (void)buildMenu:(UIWindow *)win {
    CGFloat W = 270, H = 250;
    UIView *m = [[UIView alloc] initWithFrame:CGRectMake(win.bounds.size.width - W - 16, 180, W, H)];
    m.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.96];
    m.layer.cornerRadius = 16;
    m.hidden = YES;

    [m addSubview:[self labelWithFrame:CGRectMake(16, 12, W - 32, 22) text:@"👾 Menu" size:16 bold:YES]];

    // Row 1: clock & battery
    [m addSubview:[self labelWithFrame:CGRectMake(16, 52, 180, 22) text:@"Đồng hồ & pin" size:14 bold:NO]];
    self.infoSwitch = [UISwitch new];
    self.infoSwitch.frame = CGRectMake(W - 16 - 51, 46, 51, 31);
    [self.infoSwitch addTarget:self action:@selector(infoSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    [m addSubview:self.infoSwitch];

    // Row 2: looping video
    [m addSubview:[self labelWithFrame:CGRectMake(16, 90, 180, 22) text:@"Video vòng lặp" size:14 bold:NO]];
    self.videoSwitch = [UISwitch new];
    self.videoSwitch.frame = CGRectMake(W - 16 - 51, 84, 51, 31);
    [self.videoSwitch addTarget:self action:@selector(videoSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    [m addSubview:self.videoSwitch];

    // Row 3: size slider
    [m addSubview:[self labelWithFrame:CGRectMake(16, 128, 200, 22) text:@"Kích thước video" size:14 bold:NO]];
    self.sizeSlider = [[UISlider alloc] initWithFrame:CGRectMake(16, 156, W - 32, 30)];
    self.sizeSlider.minimumValue = 60;
    self.sizeSlider.maximumValue = 260;
    self.sizeSlider.value = 150;
    [self.sizeSlider addTarget:self action:@selector(sizeChanged) forControlEvents:UIControlEventValueChanged];
    [m addSubview:self.sizeSlider];

    // Row 4: pick video file
    UIButton *pick = [UIButton buttonWithType:UIButtonTypeSystem];
    pick.frame = CGRectMake(16, 200, W - 32, 34);
    pick.backgroundColor = [UIColor colorWithWhite:0.2 alpha:1];
    pick.layer.cornerRadius = 8;
    [pick setTitle:@"Chọn video từ Files" forState:UIControlStateNormal];
    [pick setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [pick addTarget:self action:@selector(pickVideo) forControlEvents:UIControlEventTouchUpInside];
    [m addSubview:pick];

    [win addSubview:m];
    self.menu = m;
}

- (void)buildInfoBox:(UIWindow *)win {
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(20, 60, 130, 56)];
    box.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
    box.layer.cornerRadius = 12;
    box.hidden = YES;

    self.timeLabel = [self labelWithFrame:CGRectMake(0, 6, 130, 26) text:@"--:--:--" size:20 bold:YES];
    self.timeLabel.font = [UIFont monospacedDigitSystemFontOfSize:20 weight:UIFontWeightBold];
    self.timeLabel.textAlignment = NSTextAlignmentCenter;

    self.batteryLabel = [self labelWithFrame:CGRectMake(0, 32, 130, 18) text:@"" size:12 bold:NO];
    self.batteryLabel.textAlignment = NSTextAlignmentCenter;

    [box addSubview:self.timeLabel];
    [box addSubview:self.batteryLabel];
    [self makeDraggable:box];
    [win addSubview:box];
    self.infoBox = box;
}

- (void)buildVideoBox:(UIWindow *)win {
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(20, 140, 150, 150 * self.videoAspect)];
    box.backgroundColor = UIColor.blackColor;
    box.layer.cornerRadius = 14;
    box.layer.masksToBounds = YES;
    box.layer.borderWidth = 1.5;
    box.layer.borderColor = UIColor.whiteColor.CGColor;
    box.hidden = YES;
    [self makeDraggable:box];
    [win addSubview:box];
    self.videoBox = box;
}

#pragma mark - Actions

- (void)toggleMenu {
    self.menu.hidden = !self.menu.hidden;
}

- (void)infoSwitchChanged:(UISwitch *)s {
    self.infoBox.hidden = !s.on;
}

- (void)videoSwitchChanged:(UISwitch *)s {
    if (!s.on) {
        [self stopVideo];
        return;
    }
    if (![[NSFileManager defaultManager] fileExistsAtPath:VideoPath()]) {
        s.on = NO;
        [self pickVideo];
        return;
    }
    [self startVideo];
}

- (void)sizeChanged {
    [self resizeVideo];
}

- (void)pickVideo {
    UIDocumentPickerViewController *p =
        [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.movie"]
                                                               inMode:UIDocumentPickerModeImport];
    p.delegate = self;
    [[self topViewController] presentViewController:p animated:YES completion:nil];
}

#pragma mark - UIDocumentPickerDelegate

- (void)documentPicker:(UIDocumentPickerViewController *)controller
didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *src = urls.firstObject;
    if (!src) return;

    BOOL scoped = [src startAccessingSecurityScopedResource];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *dst = [NSURL fileURLWithPath:VideoPath()];
    [fm removeItemAtURL:dst error:nil];

    NSError *err = nil;
    [fm copyItemAtURL:src toURL:dst error:&err];
    if (scoped) [src stopAccessingSecurityScopedResource];

    if (err) {
        NSLog(@"[GTok] Copy video failed: %@", err);
        return;
    }
    self.videoSwitch.on = YES;
    [self startVideo];
}

#pragma mark - Video

- (void)startVideo {
    [self stopVideo];

    NSURL *url = [NSURL fileURLWithPath:VideoPath()];
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];

    AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    if (track && track.naturalSize.width > 0) {
        CGSize s = CGSizeApplyAffineTransform(track.naturalSize, track.preferredTransform);
        self.videoAspect = fabs(s.height) / fabs(s.width);
    }

    self.player = [AVQueuePlayer queuePlayerWithItems:@[]];
    self.player.muted = YES;
    self.looper = [AVPlayerLooper playerLooperWithPlayer:self.player templateItem:item];

    self.playerLayer = [AVPlayerLayer playerLayerWithPlayer:self.player];
    self.playerLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    [self.videoBox.layer addSublayer:self.playerLayer];

    self.videoBox.hidden = NO;
    [self resizeVideo];
    [self.player play];
}

- (void)stopVideo {
    [self.player pause];
    [self.playerLayer removeFromSuperlayer];
    self.playerLayer = nil;
    self.looper = nil;
    self.player = nil;
    self.videoBox.hidden = YES;
}

- (void)resizeVideo {
    CGFloat w = self.sizeSlider.value;
    CGFloat h = w * self.videoAspect;

    CGRect f = self.videoBox.frame;
    f.size = CGSizeMake(w, h);
    self.videoBox.frame = f;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.playerLayer.frame = self.videoBox.bounds;
    [CATransaction commit];
}

#pragma mark - Clock & battery

- (void)tick {
    self.timeLabel.text = [self.formatter stringFromDate:[NSDate date]];

    UIDevice *d = UIDevice.currentDevice;
    float level = d.batteryLevel;
    BOOL charging = (d.batteryState == UIDeviceBatteryStateCharging ||
                     d.batteryState == UIDeviceBatteryStateFull);
    NSString *icon = charging ? @"⚡️" : @"🔋";
    self.batteryLabel.text = (level < 0)
        ? @"🔋 --"
        : [NSString stringWithFormat:@"%@ %d%%", icon, (int)lroundf(level * 100)];
}

@end

#pragma mark - Entry point

__attribute__((constructor))
static void GTokInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[TweakController shared] tryAttach];
    });
}
