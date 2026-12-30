import 'package:flutter/widgets.dart';

/// Lightweight 3-language localization (no codegen). English is the fallback.
/// Locale codes: en · sw · zh
class AppText {
  AppText(this.code);
  final String code;

  static const supported = ['en', 'sw', 'zh'];
  static const names = {'en': 'English', 'sw': 'Kiswahili', 'zh': '中文'};

  static String resolve(String? saved, Locale device) {
    if (saved != null && supported.contains(saved)) return saved;
    if (supported.contains(device.languageCode)) return device.languageCode;
    return 'en';
  }

  String t(String key) => _map[key]?[code] ?? _map[key]?['en'] ?? key;

  /// with a single {} placeholder
  String p(String key, Object v) => t(key).replaceAll('{}', '$v');
}

extension AppTextX on BuildContext {
  AppText get tr => AppText(AppTextScope.of(this));
  String tt(String key) => tr.t(key);
}

/// Provides the current locale code down the tree; rebuilds on change.
class AppTextScope extends InheritedWidget {
  const AppTextScope({super.key, required this.code, required super.child});
  final String code;

  static String of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<AppTextScope>()?.code ?? 'en';

  @override
  bool updateShouldNotify(AppTextScope old) => old.code != code;
}

const _map = <String, Map<String, String>>{
  // ---- VpnService disclosure ----
  'disclosure.title': {'en': 'Before you use the VPN'},
  'disclosure.vpnTitle': {'en': 'Why the app uses VpnService'},
  'disclosure.vpnBody': {'en': 'Mbunie VPN uses the Android VpnService to create an encrypted tunnel from your device to our VPN servers, so that your internet traffic travels through that tunnel. This is the main function of the app. Android will ask you to allow the VPN connection.'},
  'disclosure.dataTitle': {'en': 'Data we collect'},
  'disclosure.dataBody': {'en': 'Your email or phone number, a device identifier, device model, operating system and app version, whether the VPN is connected, connection error messages, the amount of data used, your IP address at sign-up, your plan and payment records, and the messages and photos you send to our support in the app.'},
  'disclosure.useTitle': {'en': 'What it is used for'},
  'disclosure.useBody': {'en': 'To sign you in, apply your plan and device limit, run the service, fix connection problems and prevent abuse. We do not log the websites you visit, your DNS queries or the content of your traffic, and we do not sell your data or use the VPN for advertising.'},
  'disclosure.privacy': {'en': 'Read the Privacy Policy'},
  'disclosure.agree': {'en': 'Agree and continue'},
  'disclosure.decline': {'en': 'Decline and close'},
  // ---- common ----
  'app.name': {'en': 'Mbunie VPN', 'sw': 'Mbunie VPN', 'zh': 'Mbunie VPN'},
  'common.retry': {'en': 'Try again', 'sw': 'Jaribu tena', 'zh': '重试'},
  'common.continue': {'en': 'Continue', 'sw': 'Endelea', 'zh': '继续'},
  'common.cancel': {'en': 'Cancel', 'sw': 'Ghairi', 'zh': '取消'},
  'common.change': {'en': 'Change', 'sw': 'Badilisha', 'zh': '更改'},
  'common.check': {'en': 'Check', 'sw': 'Angalia', 'zh': '查看'},
  'common.close': {'en': 'Close', 'sw': 'Funga', 'zh': '关闭'},
  'offline.title': {
    'en': "Can't reach Mbunie VPN",
    'sw': 'Imeshindwa kufikia Mbunie VPN',
    'zh': '无法连接 Mbunie VPN',
  },
  'offline.body': {
    'en': 'Your network may be blocking our server. Check your internet or try another network (Wi-Fi or mobile data). We keep trying every 30 seconds.',
    'sw': 'Huenda mtandao wako unazuia server yetu. Angalia intaneti yako au jaribu mtandao mwingine (Wi-Fi au data ya simu). Tunaendelea kujaribu kila sekunde 30.',
    'zh': '您的网络可能屏蔽了我们的服务器。请检查网络，或换一个网络（Wi-Fi 或移动数据）。我们每 30 秒自动重试。',
  },

  // ---- auth ----
  'auth.tagline': {
    'en': 'Unlimited internet. Sign in with your email.',
    'sw': 'Intaneti bila mipaka. Ingia kwa email.',
    'zh': '无限网络。使用邮箱登录。',
  },
  'auth.sentTo': {
    'en': 'We sent a 6-digit code to\n{}',
    'sw': 'Tumetuma msimbo wa tarakimu 6 kwenda\n{}',
    'zh': '我们已向 {} 发送了 6 位验证码',
  },
  'auth.idHint': {
    'en': 'you@email.com',
    'sw': 'barua@pepe.com',
    'zh': 'you@email.com',
  },
  'auth.sendCode': {'en': 'Send code', 'sw': 'Tuma msimbo', 'zh': '发送验证码'},
  'auth.codeHint': {'en': '••••••', 'sw': '••••••', 'zh': '••••••'},
  'auth.verify': {
    'en': 'Verify & sign in',
    'sw': 'Thibitisha na uingie',
    'zh': '验证并登录',
  },
  'auth.changeId': {
    'en': 'Change number / email',
    'sw': 'Badilisha namba / email',
    'zh': '更改手机号 / 邮箱',
  },
  'auth.debugCode': {
    'en': 'Test code: {}',
    'sw': 'Msimbo wa majaribio: {}',
    'zh': '测试码：{}',
  },
  'auth.legal': {
    'en':
        'By continuing you agree to the Terms of Service\nand Privacy Policy.',
    'sw': 'Kwa kuendelea unakubali Masharti ya Huduma\nna Sera ya Faragha.',
    'zh': '继续即表示您同意服务条款和隐私政策。',
  },
  'auth.netError': {
    'en': 'Network error. Check your connection.',
    'sw': 'Tatizo la mtandao. Angalia muunganisho.',
    'zh': '网络错误，请检查连接。',
  },

  // ---- plans ----
  'plans.title': {
    'en': 'Choose a plan',
    'sw': 'Chagua kifurushi',
    'zh': '选择套餐',
  },
  'plans.headline': {
    'en': 'Unlock the full internet',
    'sw': 'Fungua intaneti nzima',
    'zh': '畅享完整互联网',
  },
  'plans.sub': {
    'en': 'High speed · no traffic logs · multiple devices',
    'sw': 'Kasi ya juu · hakuna kumbukumbu za matumizi · vifaa vingi',
    'zh': '高速 · 无流量日志 · 多设备',
  },
  'plans.processing': {
    'en': 'Your payment is being processed…',
    'sw': 'Malipo yako yanashughulikiwa…',
    'zh': '正在处理您的付款…',
  },
  'plans.loadError': {
    'en': 'Could not load plans. Try again.',
    'sw': 'Imeshindwa kupakia mipango. Jaribu tena.',
    'zh': '无法加载套餐，请重试。',
  },
  'plans.choose': {'en': 'Choose plan', 'sw': 'Chagua kifurushi', 'zh': '选择套餐'},
  'plans.statusTitle': {'en': 'Your plan', 'sw': 'Kifurushi chako', 'zh': '我的套餐'},
  'plans.noActive': {
    'en': 'This account has no active plan.',
    'sw': 'Akaunti hii haina kifurushi kinachotumika.',
    'zh': '此账户没有有效套餐。',
  },
  'plans.active': {
    'en': 'Your plan is active.',
    'sw': 'Kifurushi chako kinatumika.',
    'zh': '您的套餐有效。',
  },
  'plans.popular': {'en': 'Popular', 'sw': 'Maarufu', 'zh': '热门'},
  'plans.perMonth': {'en': '{} / month', 'sw': '{} / mwezi', 'zh': '{} / 月'},
  'plans.days': {'en': '{} days', 'sw': 'Siku {}', 'zh': '{} 天'},
  'plans.devices': {
    'en': '{} devices at once',
    'sw': 'Vifaa {} kwa wakati mmoja',
    'zh': '同时 {} 台设备',
  },
  'plans.unlimited': {
    'en': 'Unlimited data',
    'sw': 'Data bila kikomo',
    'zh': '无限流量',
  },
  'plans.protocols': {
    'en': 'VLESS-REALITY + Hysteria2',
    'sw': 'VLESS-REALITY + Hysteria2',
    'zh': 'VLESS-REALITY + Hysteria2',
  },
  'plans.payFooter': {
    'en': 'Secure payment via Alipay · WeChat · Card · Crypto',
    'sw': 'Malipo salama kupitia Alipay · WeChat · Kadi · Crypto',
    'zh': '通过支付宝 · 微信 · 银行卡 · 加密货币安全支付',
  },
  'plans.logout': {'en': 'Log out', 'sw': 'Toka', 'zh': '退出'},

  // ---- checkout ----
  'checkout.title': {'en': 'Payment', 'sw': 'Malipo', 'zh': '付款'},
  'checkout.pickMethod': {
    'en': 'Choose a payment method',
    'sw': 'Chagua njia ya malipo',
    'zh': '选择支付方式',
  },
  'checkout.instant': {
    'en': 'Instant payment',
    'sw': 'Malipo ya papo hapo',
    'zh': '即时支付',
  },
  'checkout.instantSub': {
    'en': 'Pay and get access automatically',
    'sw': 'Lipa na upate access moja kwa moja',
    'zh': '付款后自动开通',
  },
  'checkout.manualSection': {
    'en': 'Or pay manually',
    'sw': 'Au lipa kwa mkono',
    'zh': '或手动付款',
  },
  'checkout.openingPay': {
    'en': 'Opening payment page…',
    'sw': 'Inafungua ukurasa wa malipo…',
    'zh': '正在打开支付页面…',
  },
  'checkout.waitingAuto': {
    'en': 'Waiting for payment…',
    'sw': 'Inasubiri malipo yakamilike…',
    'zh': '等待付款完成…',
  },
  'checkout.waitingAutoBody': {
    'en':
        'Finish the payment in the page that opened. The app unlocks automatically.',
    'sw':
        'Kamilisha malipo kwenye ukurasa uliofunguka. App itajiwasha yenyewe.',
    'zh': '在打开的页面中完成付款。应用将自动解锁。',
  },
  'checkout.noMethods': {
    'en': 'No payment methods are set up yet. Contact support.',
    'sw': 'Njia za malipo hazijawekwa bado. Wasiliana na support.',
    'zh': '尚未设置支付方式。请联系客服。',
  },
  'checkout.payWith': {
    'en': 'Pay with {}',
    'sw': 'Lipa kwa {}',
    'zh': '使用 {} 支付',
  },
  'checkout.payAmount': {
    'en': 'Pay this amount',
    'sw': 'Lipa kiasi hiki',
    'zh': '支付此金额',
  },
  'checkout.uploadProof': {
    'en': 'Upload payment proof',
    'sw': 'Pakia uthibitisho wa malipo',
    'zh': '上传付款凭证',
  },
  'checkout.pickImage': {
    'en': 'Choose a receipt / screenshot',
    'sw': 'Chagua picha ya risiti / screenshot',
    'zh': '选择收据 / 截图',
  },
  'checkout.changeImage': {
    'en': 'Change image',
    'sw': 'Badilisha picha',
    'zh': '更换图片',
  },
  'checkout.noteHint': {
    'en': 'Payment reference (optional)',
    'sw': 'Kumbukumbu ya malipo (hiari)',
    'zh': '付款备注（可选）',
  },
  'checkout.submit': {
    'en': 'Submit for approval',
    'sw': 'Tuma kwa uthibitisho',
    'zh': '提交审核',
  },
  'checkout.waitingTitle': {
    'en': 'Waiting for admin approval',
    'sw': 'Inasubiri idhini ya admin',
    'zh': '等待管理员审批',
  },
  'checkout.waitingBody': {
    'en':
        'We received your proof. An admin will review and approve it as soon as possible. The app will unlock automatically once approved.',
    'sw':
        'Tumepokea uthibitisho wako. Admin ataangalia na kuidhinisha haraka iwezekanavyo. App itajiwasha yenyewe ukishaidhinishwa.',
    'zh': '我们已收到您的凭证。管理员将尽快审核批准。批准后应用将自动解锁。',
  },
  'checkout.failStart': {
    'en': 'Failed. Try again.',
    'sw': 'Imeshindwa. Jaribu tena.',
    'zh': '失败，请重试。',
  },
  'checkout.failUpload': {
    'en': 'Upload failed. Try again.',
    'sw': 'Imeshindwa kupakia. Jaribu tena.',
    'zh': '上传失败，请重试。',
  },

  // ---- home ----
  'home.connected': {'en': 'Connected', 'sw': 'Umeunganishwa', 'zh': '已连接'},
  'home.connecting': {'en': 'Connecting…', 'sw': 'Inaunganisha…', 'zh': '连接中…'},
  'home.reconnecting': {
    'en': 'Reconnecting…',
    'sw': 'Inaunganisha upya…',
    'zh': '重新连接中…',
  },
  'home.failed': {'en': 'Failed', 'sw': 'Imeshindwa', 'zh': '失败'},
  'home.disconnected': {
    'en': 'Not connected',
    'sw': 'Hujaunganishwa',
    'zh': '未连接',
  },
  'home.subConnected': {
    'en': 'Your traffic is hidden and encrypted',
    'sw': 'Trafiki yako imefichwa na imesimbwa',
    'zh': '您的流量已隐藏并加密',
  },
  'home.subConnecting': {
    'en': 'Setting up a secure route',
    'sw': 'Tunaanzisha njia salama',
    'zh': '正在建立安全通道',
  },
  'home.subReconnecting': {
    'en': 'The connection dropped briefly',
    'sw': 'Muunganisho ulikatika kidogo',
    'zh': '连接短暂中断',
  },
  'home.subFailed': {'en': 'Try again', 'sw': 'Jaribu tena', 'zh': '请重试'},
  'home.subIdle': {
    'en': 'Your traffic is exposed',
    'sw': 'Trafiki yako iko wazi',
    'zh': '您的流量未受保护',
  },
  'home.daysLeft': {'en': '{} days', 'sw': 'Siku {}', 'zh': '{} 天'},
  'home.currentServer': {
    'en': 'Current server',
    'sw': 'Seva ya sasa',
    'zh': '当前服务器',
  },
  'home.optimizedFor': {
    'en': 'Optimized for {}',
    'sw': 'Imeboreshwa kwa {}',
    'zh': '为 {} 优化',
  },
  'home.session': {'en': 'Session', 'sw': 'Kikao', 'zh': '会话'},
  'home.download': {'en': 'Download', 'sw': 'Pakua', 'zh': '下载'},
  'home.upload': {'en': 'Upload', 'sw': 'Pakia', 'zh': '上传'},
  'home.protocol': {'en': 'Protocol', 'sw': 'Protocol', 'zh': '协议'},
  'home.details': {'en': 'Details', 'sw': 'Zaidi', 'zh': '详情'},
  'home.demoNote': {
    'en':
        'The real tunnel is not wired on this platform yet. Use the desktop version for now.',
    'sw':
        'Toleo la simu bado halijaunganisha tunnel halisi. Tumia toleo la kompyuta kwa sasa.',
    'zh': '此平台尚未接入真实隧道。目前请使用桌面版。',
  },
  'home.subExpired': {
    'en': 'Your plan has expired. Renew to keep going.',
    'sw': 'Kifurushi chako kimeisha. Renew ili kuendelea.',
    'zh': '您的套餐已过期。请续订以继续。',
  },
  'home.subSuspended': {
    'en': 'Your account is suspended. Contact support.',
    'sw': 'Akaunti imesimamishwa. Wasiliana na support.',
    'zh': '您的账户已被暂停。请联系客服。',
  },
  'home.renew': {'en': 'Renew', 'sw': 'Renew', 'zh': '续订'},
  'home.endsInDays': {'en': 'Your plan ends in {} days. Renew to stay connected.'},
  'home.endsInHours': {'en': 'Your plan ends in {} hours. Renew to stay connected.'},
  'home.updateAvailable': {'en': 'A new version ({}) is available with fixes and better speed.'},
  'home.updateRequired': {'en': 'This version is no longer supported. Update to keep using Mbunie VPN.'},
  'home.update': {'en': 'Update'},
  'home.install': {'en': 'Install'},
  'tray.connect': {'en': 'Connect'},
  'tray.disconnect': {'en': 'Disconnect'},
  'tray.open': {'en': 'Open Mbunie VPN'},
  'tray.quit': {'en': 'Quit'},
  'home.updateDownloading': {'en': 'Downloading version {}… {pct}%'},
  'home.updateReady': {'en': 'Version {} is downloaded and ready to install.'},
  'home.updateInstalling': {'en': 'Installing version {}… Mbunie VPN will reopen in a moment.'},
  'update.failed': {'en': 'The download failed. Tap Update to try again.'},
  'update.title': {'en': 'Update available'},
  'update.body': {'en': 'Mbunie VPN {} is out with fixes and better speed. Update now?'},
  'update.bodyRequired': {'en': 'Mbunie VPN {} is required: this version is no longer supported.'},
  'update.later': {'en': 'Later'},
  'update.now': {'en': 'Update now'},
  'home.pendingProof': {
    'en':
        'Your payment is awaiting admin approval. Access unlocks once approved.',
    'sw':
        'Malipo yako yanasubiri idhini ya admin. Utapata access ukishaidhinishwa.',
    'zh': '您的付款正在等待管理员审批。批准后即可使用。',
  },
  'home.pendingNoProof': {
    'en': 'You have an incomplete payment. Open "Plan & payment" to finish.',
    'sw':
        'Una malipo ambayo hayajakamilika. Fungua "Kifurushi & malipo" kumalizia.',
    'zh': '您有一笔未完成的付款。打开"套餐与付款"以完成。',
  },

  // ---- servers ----
  'servers.title': {
    'en': 'Choose a server',
    'sw': 'Chagua seva',
    'zh': '选择服务器',
  },
  'servers.optimalTitle': {
    'en': 'Best server automatically',
    'sw': 'Seva bora kiotomatiki',
    'zh': '自动选择最佳服务器',
  },
  'servers.optimalSub': {
    'en': 'Connect to the fastest server',
    'sw': 'Unganisha kwenye seva ya haraka zaidi',
    'zh': '连接到最快的服务器',
  },
  'servers.unavailable': {
    'en': 'This server is not available right now. Try another one.',
    'sw': 'Seva hii haipatikani kwa sasa. Jaribu nyingine.',
    'zh': '此服务器暂时不可用，请换一个。',
  },

  // ---- session stats ----
  'stats.title': {
    'en': 'Session stats',
    'sw': 'Takwimu za kikao',
    'zh': '会话统计',
  },
  'stats.secure': {
    'en': 'Secure connection',
    'sw': 'Muunganisho salama',
    'zh': '安全连接',
  },
  'stats.duration': {'en': 'DURATION', 'sw': 'MUDA', 'zh': '时长'},
  'stats.throughput': {'en': 'Throughput', 'sw': 'Mwendokasi', 'zh': '吞吐量'},
  'stats.downloaded': {'en': 'Downloaded', 'sw': 'Imepakuliwa', 'zh': '已下载'},
  'stats.uploaded': {'en': 'Uploaded', 'sw': 'Imepakiwa', 'zh': '已上传'},
  'stats.peak': {'en': 'Peak', 'sw': 'Kilele', 'zh': '峰值'},

  // ---- settings ----
  'settings.title': {'en': 'Settings', 'sw': 'Mipangilio', 'zh': '设置'},
  'settings.account': {'en': 'Account', 'sw': 'Akaunti', 'zh': '账户'},
  'settings.user': {'en': 'User', 'sw': 'Mtumiaji', 'zh': '用户'},
  'settings.noPlan': {
    'en': 'No active plan',
    'sw': 'Hakuna kifurushi hai',
    'zh': '无有效套餐',
  },
  'settings.planAndPay': {
    'en': 'Plan & payment',
    'sw': 'Kifurushi & malipo',
    'zh': '套餐与付款',
  },
  'settings.daysRemain': {
    'en': '{} days remaining',
    'sw': 'siku {} zimebaki',
    'zh': '剩余 {} 天',
  },
  'settings.expired': {'en': 'expired', 'sw': 'imeisha', 'zh': '已过期'},
  'settings.logout': {'en': 'Log out', 'sw': 'Toka', 'zh': '退出登录'},
  'settings.logoutConfirm': {
    'en': 'You will need to sign in again with a code.',
    'sw': 'Utahitaji kuingia tena kwa msimbo.',
    'zh': '您需要使用验证码重新登录。',
  },
  'settings.connection': {'en': 'Connection', 'sw': 'Muunganisho', 'zh': '连接'},
  'settings.killSwitch': {
    'en': 'Kill-switch',
    'sw': 'Kill-switch',
    'zh': '断网保护',
  },
  'settings.killSwitchSub': {
    'en': 'Block all internet if the VPN drops',
    'sw': 'Zuia intaneti yote endapo VPN itakatika',
    'zh': 'VPN 断开时阻断所有网络',
  },
  'settings.autoConnect': {
    'en': 'Connect on launch',
    'sw': 'Unganisha app ikianzishwa',
    'zh': '启动时连接',
  },
  'settings.autoConnectSub': {
    'en': 'Automatically connect to the last server',
    'sw': 'Jiunganishe kiotomatiki kwenye seva ya mwisho',
    'zh': '自动连接到上次的服务器',
  },
  'settings.autoReconnect': {
    'en': 'Auto-reconnect',
    'sw': 'Unganisha upya kiotomatiki',
    'zh': '自动重连',
  },
  'settings.autoReconnectSub': {
    'en': 'After a network change or drop',
    'sw': 'Baada ya kubadilika kwa mtandao au kukatika',
    'zh': '网络变化或断开后',
  },
  'settings.protocol': {'en': 'Protocol', 'sw': 'Protocol', 'zh': '协议'},
  'settings.protoAuto': {
    'en': 'Auto — picks the fastest',
    'sw': 'Auto — huchagua ya haraka',
    'zh': 'Auto — 自动选择最快',
  },
  'settings.protoReality': {
    'en': 'Disguised as HTTPS (TCP)',
    'sw': 'Ficha kama HTTPS (TCP)',
    'zh': '伪装为 HTTPS (TCP)',
  },
  'settings.protoHy2': {
    'en': 'High speed (QUIC/UDP)',
    'sw': 'Kasi ya juu (QUIC/UDP)',
    'zh': '高速 (QUIC/UDP)',
  },
  'settings.protoOpenVpn': {
    'en': 'China stable fallback (OpenVPN)',
    'sw': 'Fallback imara China (OpenVPN)',
    'zh': '中国稳定备用线路 (OpenVPN)',
  },
  'settings.ovpn': {
    'en': 'OpenVPN profile (.ovpn)',
    'sw': 'Profile ya OpenVPN (.ovpn)',
    'zh': 'OpenVPN 配置文件 (.ovpn)',
  },
  'settings.ovpnSub': {
    'en': 'Use with the OpenVPN Connect app',
    'sw': 'Itumie kwenye app ya OpenVPN Connect',
    'zh': '用于 OpenVPN Connect 应用',
  },
  'iphone.title': {
    'en': 'Use on iPhone',
    'sw': 'Tumia kwenye iPhone',
    'zh': '在 iPhone 上使用',
  },
  'iphone.sub': {
    'en': 'Scan a code to set up the sing-box app',
    'sw': 'Scan code ili kuweka app ya sing-box',
    'zh': '扫码设置 sing-box 应用',
  },
  'iphone.step1': {
    'en': 'On the iPhone, install sing-box from the App Store (it needs an Apple ID from outside mainland China).',
    'sw': 'Kwenye iPhone, sakinisha sing-box kutoka App Store (inahitaji Apple ID ya nje ya China bara).',
    'zh': '在 iPhone 上从 App Store 安装 sing-box（需要中国大陆以外的 Apple ID）。',
  },
  'iphone.appStore': {
    'en': 'sing-box on the App Store',
    'sw': 'sing-box kwenye App Store',
    'zh': 'App Store 上的 sing-box',
  },
  'iphone.step2': {
    'en': 'Scan this code with the iPhone camera, tap "Open in sing-box", then tap Create.',
    'sw': 'Scan code hii kwa kamera ya iPhone, bonyeza "Open in sing-box", kisha Create.',
    'zh': '用 iPhone 相机扫描此码，点击“在 sing-box 中打开”，然后点击“创建”。',
  },
  'iphone.step3': {
    'en': 'In sing-box, open Dashboard and tap Start. Allow the VPN request the first time.',
    'sw': 'Ndani ya sing-box, fungua Dashboard na bonyeza Start. Ruhusu ombi la VPN mara ya kwanza.',
    'zh': '在 sing-box 中打开“仪表盘”并点击“启动”。首次请允许 VPN 请求。',
  },
  'iphone.private': {
    'en': 'This code is your personal access. Do not share it.',
    'sw': 'Code hii ni ufikiaji wako binafsi. Usiishiriki na wengine.',
    'zh': '此码是您的个人访问凭证，请勿分享。',
  },
  'iphone.copy': {
    'en': 'Copy iPhone link',
    'sw': 'Nakili link ya iPhone',
    'zh': '复制 iPhone 链接',
  },
  'iphone.copied': {
    'en': 'iPhone link copied',
    'sw': 'Link ya iPhone imenakiliwa',
    'zh': '已复制 iPhone 链接',
  },
  'iphone.manual': {
    'en': 'No camera? Send the link to the iPhone, then in sing-box tap Profiles → New Profile → Remote, paste it and tap Create.',
    'sw': 'Hakuna kamera? Tuma link kwa iPhone, kisha ndani ya sing-box bonyeza Profiles → New Profile → Remote, ibandike na bonyeza Create.',
    'zh': '无法扫码？把链接发到 iPhone，在 sing-box 中点击“配置”→“新建配置”→“远程”，粘贴后点击“创建”。',
  },
  'settings.ovpnNotReady': {
    'en': 'Your OpenVPN profile is not ready yet. Try again in a minute.',
    'sw': 'Profile yako ya OpenVPN bado haijawa tayari. Jaribu tena baada ya dakika moja.',
    'zh': '您的 OpenVPN 配置文件尚未就绪，请一分钟后再试。',
  },
  'settings.ovpnNoPlan': {
    'en': 'You need an active plan to get an OpenVPN profile.',
    'sw': 'Unahitaji plan iliyo hai ili kupata profile ya OpenVPN.',
    'zh': '需要有效套餐才能获取 OpenVPN 配置文件。',
  },
  'settings.ovpnFailed': {
    'en': 'Could not download the OpenVPN profile. Check your connection and try again.',
    'sw': 'Imeshindikana kupakua profile ya OpenVPN. Angalia mtandao wako, kisha jaribu tena.',
    'zh': '无法下载 OpenVPN 配置文件，请检查网络后重试。',
  },
  'settings.language': {'en': 'Language', 'sw': 'Lugha', 'zh': '语言'},
  'settings.about': {'en': 'About', 'sw': 'Kuhusu', 'zh': '关于'},
  'settings.version': {'en': 'Version', 'sw': 'Toleo', 'zh': '版本'},
  'settings.alwaysOn': {'en': 'Always-on VPN'},
  'settings.alwaysOnSub': {
    'en': 'Keep Mbunie VPN on all the time, even after a restart. Open Android VPN settings, tap the gear next to Mbunie VPN and turn on Always-on VPN. On Infinix, Tecno or Xiaomi phones also allow Mbunie VPN to auto-start and run without battery limits.',
  },
  'settings.copyPeer': {
    'en': 'Copy Peer ID',
    'sw': 'Nakili Peer ID',
    'zh': '复制 Peer ID',
  },
  'settings.peerCopied': {
    'en': 'Peer ID copied',
    'sw': 'Peer ID imenakiliwa',
    'zh': '已复制 Peer ID',
  },
  'settings.tos': {
    'en': 'Terms of Service',
    'sw': 'Masharti ya Huduma',
    'zh': '服务条款',
  },
  'settings.privacy': {
    'en': 'Privacy Policy',
    'sw': 'Sera ya Faragha',
    'zh': '隐私政策',
  },
  'settings.deleteAccount': {
    'en': 'Delete account',
    'sw': 'Futa akaunti',
    'zh': '删除账户',
  },

  // ---- nav ----
  'nav.home': {'en': 'Home', 'sw': 'Nyumbani', 'zh': '主页'},
  'nav.servers': {'en': 'Servers', 'sw': 'Seva', 'zh': '服务器'},
  'nav.settings': {'en': 'Settings', 'sw': 'Mipangilio', 'zh': '设置'},
  'nav.help': {'en': 'Message', 'sw': 'Ujumbe', 'zh': '消息'},

  'help.title': {'en': 'Message', 'sw': 'Ujumbe', 'zh': '消息'},
  'help.reply': {'en': 'Reply', 'sw': 'Jibu', 'zh': '回复'},
  'help.copy': {'en': 'Copy', 'sw': 'Nakili', 'zh': '复制'},
  'help.edit': {'en': 'Edit', 'sw': 'Hariri', 'zh': '编辑'},
  'help.delete': {'en': 'Delete', 'sw': 'Futa', 'zh': '删除'},
  'help.deleteAsk': {'en': 'Delete this message?', 'sw': 'Ufute ujumbe huu?', 'zh': '删除这条消息？'},
  'help.cancel': {'en': 'Cancel', 'sw': 'Ghairi', 'zh': '取消'},
  'help.editing': {'en': 'Editing message', 'sw': 'Unahariri ujumbe', 'zh': '正在编辑消息'},
  'help.edited': {'en': 'edited', 'sw': 'umehaririwa', 'zh': '已编辑'},
  'help.empty': {
    'en': 'Tell us the problem or what you think. Our team answers here.',
    'sw': 'Tueleze tatizo au maoni yako. Timu yetu itakujibu hapa.',
    'zh': '请描述您的问题或建议，我们会在这里回复您。',
  },
  'help.hint': {'en': 'Write a message', 'sw': 'Andika ujumbe', 'zh': '输入消息'},
  'help.send': {'en': 'Send', 'sw': 'Tuma', 'zh': '发送'},
  'help.photo': {'en': 'Send a screenshot', 'sw': 'Tuma picha', 'zh': '发送截图'},
  'help.photoTooBig': {
    'en': 'That photo is larger than 6 MB.',
    'sw': 'Picha hiyo ni kubwa kuliko MB 6.',
    'zh': '图片超过 6 MB。',
  },
  'help.otherFile': {
    'en': 'A file you can open on mbuniehub.com',
    'sw': 'Faili unaloweza kufungua mbuniehub.com',
    'zh': '请在 mbuniehub.com 打开此文件',
  },
  'help.offline': {
    'en': 'Could not reach support. Check your internet, or email support@mbuniehub.com.',
    'sw': 'Imeshindikana kufikia support. Angalia internet, au tuma email support@mbuniehub.com.',
    'zh': '无法连接客服。请检查网络，或发送邮件至 support@mbuniehub.com。',
  },

  'auth.hub': {'en': 'Sign in with MbunieHub', 'sw': 'Ingia kwa MbunieHub', 'zh': '使用 MbunieHub 登录'},
  'auth.hubHint': {
    'en': 'Use the same email and password as your mbuniehub.com account.',
    'sw': 'Tumia email na password ile ile ya akaunti yako ya mbuniehub.com.',
    'zh': '使用您 mbuniehub.com 账户的邮箱和密码。',
  },
  'auth.password': {'en': 'Password', 'sw': 'Password', 'zh': '密码'},
  'auth.hubSignIn': {'en': 'Sign in', 'sw': 'Ingia', 'zh': '登录'},
  'auth.useCode': {'en': 'Use an email code instead', 'sw': 'Tumia code ya email badala yake', 'zh': '改用邮箱验证码'},

  'auth.vip': {'en': 'I have a VIP code', 'sw': 'Nina VIP code', 'zh': '我有 VIP 兑换码'},
  'auth.vipHint': {
    'en': 'Type the code from your VIP pass page. No account needed.',
    'sw': 'Andika code iliyo kwenye ukurasa wa VIP pass yako. Huhitaji akaunti.',
    'zh': '输入 VIP 通行证页面上的兑换码，无需注册账户。',
  },
  'auth.vipSignIn': {'en': 'Start VPN', 'sw': 'Washa VPN', 'zh': '开始使用 VPN'},
  'auth.vipBusy': {
    'en': 'Signing in with your VIP pass…',
    'sw': 'Inaingia kwa VIP pass yako…',
    'zh': '正在使用 VIP 通行证登录…',
  },

  'vip.tagline': {
    'en': 'VIP access. Enter the code from your pass page.',
    'sw': 'VIP. Weka code uliyopewa kwenye ukurasa wa pass yako.',
    'zh': 'VIP 通道。请输入通行证页面上的兑换码。',
  },
  'vip.ended': {
    'en': 'Your VIP pass has ended. Thank you for using Mbunie VPN.',
    'sw': 'VIP pass yako imeisha muda. Asante kwa kutumia Mbunie VPN.',
    'zh': '您的 VIP 通行证已到期，感谢使用 Mbunie VPN。',
  },
  'vip.off': {
    'en': 'Your VIP pass is switched off. Please contact the organiser.',
    'sw': 'VIP pass yako imezimwa. Tafadhali wasiliana na mratibu.',
    'zh': '您的 VIP 通行证已关闭，请联系主办方。',
  },
  'vip.none': {
    'en': 'No active VIP pass on this device.',
    'sw': 'Hakuna VIP pass inayofanya kazi kwenye kifaa hiki.',
    'zh': '此设备上没有可用的 VIP 通行证。',
  },
  'vip.checkAgain': {'en': 'Check again', 'sw': 'Angalia tena', 'zh': '重新检查'},
  'vip.newCode': {'en': 'Enter another code', 'sw': 'Weka code nyingine', 'zh': '输入其他兑换码'},

  // ---- vpn controller messages ----
  'vpn.noSub': {
    'en': 'No active subscription. Buy a plan first.',
    'sw': 'Hakuna subscription hai. Lipia kifurushi kwanza.',
    'zh': '没有有效订阅。请先购买套餐。',
  },
  'vpn.failed': {
    'en': 'Connection failed.',
    'sw': 'Muunganisho umeshindwa.',
    'zh': '连接失败。',
  },
  // Short messages for customers; the full reason goes to the admin.
  'vpn.err.generic': {
    'en': 'Could not connect. Please try again.',
    'sw': 'Imeshindwa kuunganisha. Tafadhali jaribu tena.',
    'zh': '无法连接，请重试。',
  },
  'vpn.err.offline': {
    'en': 'No internet. Check your Wi-Fi or mobile data, then try again.',
    'sw': 'Hakuna internet. Angalia Wi-Fi au data, kisha jaribu tena.',
    'zh': '没有网络。请检查 Wi-Fi 或移动数据后重试。',
  },
  'vpn.err.noTraffic': {
    'en': 'Connected, but the internet is not reachable. Check your network or try another server.',
    'sw': 'Imeunganishwa, lakini internet haipatikani. Angalia mtandao wako au jaribu server nyingine.',
    'zh': '已连接，但无法访问互联网。请检查网络或换一个服务器。',
  },
  'vpn.err.otherVpn': {
    'en': 'Another VPN is on. Turn it off, then try again.',
    'sw': 'VPN nyingine imewashwa. Izime, kisha jaribu tena.',
    'zh': '另一个 VPN 正在运行。请先关闭它再重试。',
  },
  'vpn.err.admin': {
    'en': 'Open Mbunie VPN as Administrator (right-click → Run as administrator), then try again.',
    'sw': 'Fungua Mbunie VPN kama Administrator (right-click → Run as administrator), kisha jaribu tena.',
    'zh': '请以管理员身份运行 Mbunie VPN（右键 → 以管理员身份运行）后重试。',
  },
  'vpn.err.macPassword': {
    'en': 'Mbunie VPN needs your Mac password once. Press Connect and enter it.',
    'sw': 'Mbunie VPN inahitaji password ya Mac mara moja. Bonyeza Connect na uiweke.',
    'zh': 'Mbunie VPN 需要输入一次 Mac 密码。请点击连接并输入。',
  },
  'vpn.err.permission': {
    'en': 'Allow the VPN request when your phone asks, then try again.',
    'sw': 'Ruhusu ombi la VPN simu inapouliza, kisha jaribu tena.',
    'zh': '手机询问时请允许 VPN 请求，然后重试。',
  },
  'vpn.err.reinstall': {
    'en': 'Mbunie VPN is incomplete. Please reinstall it.',
    'sw': 'Mbunie VPN haijakamilika. Tafadhali isakinishe upya.',
    'zh': 'Mbunie VPN 安装不完整，请重新安装。',
  },
  'vpn.err.account': {
    'en': 'Your plan could not be checked. Sign in again or contact support.',
    'sw': 'Kifurushi chako hakijathibitishwa. Ingia tena au wasiliana na support.',
    'zh': '无法验证您的套餐。请重新登录或联系客服。',
  },
  'vpn.err.deviceRemoved': {
    'en': 'This device was removed from your account. Contact support@mbuniehub.com.',
    'sw': 'Kifaa hiki kimeondolewa kwenye akaunti yako. Wasiliana na support@mbuniehub.com.',
    'zh': '此设备已从您的账户中移除。请联系 support@mbuniehub.com。',
  },
};
