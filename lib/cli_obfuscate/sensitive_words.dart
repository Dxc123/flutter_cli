/// Apple 审核敏感词：混淆生成的接口路径和属性名中不应出现这些词。
///
/// 整词匹配，全部小写。增减敏感词只需修改这里。
const sensitiveWords = <String>{
  // 支付 / 内购 / 虚拟货币
  'pay', 'payment', 'paypal', 'alipay', 'wechat', 'wallet', 'recharge',
  'refund', 'coupon', 'subscription', 'subscribe', 'vip', 'premium', 'money',
  'cash', 'price', 'cost', 'costly', 'fee', 'buy', 'sell', 'seller', 'sale',
  'purchase', 'order', 'store', 'shop', 'bank', 'banker', 'loan', 'debt',
  'credit', 'debit', 'coin', 'token', 'crypto', 'bitcoin', 'reward', 'bonus',
  'prize', 'gift', 'free', 'freely', 'trial', 'discount', 'cheap', 'expensive',
  'billion', 'million', 'profit', 'investment', 'invest', 'stock', 'salary',
  'tip', 'tax', 'taxpayer', 'insurance', 'rent', 'rental', 'financial',
  'finance', 'banking', 'bankruptcy', 'investor', 'wealth', 'wealthy',
  'shopping', 'expense', 'wage', 'mortgage',
  // 赌博 / 彩票
  'bet', 'gamble', 'gambling', 'casino', 'lottery', 'jackpot', 'poker', 'slot',
  'wager', 'odds', 'lucky', 'luck',
  // 平台 / 竞品
  'apple', 'ios', 'iphone', 'ipad', 'mac', 'google', 'android', 'huawei',
  'xiaomi', 'samsung', 'facebook', 'tiktok',
  // 热更新 / 动态代码 / 测试 / 破解
  'update', 'upgrade', 'hotfix', 'patch', 'download', 'install', 'installation',
  'script', 'eval', 'inject', 'hook', 'plugin', 'debug', 'test', 'beta', 'demo',
  'mock', 'fake', 'sandbox', 'cheat', 'hack', 'crack', 'jailbreak', 'root',
  'proxy', 'vpn', 'spy', 'track', 'tracking', 'release', 'hardware',
  'testing', 'exploit', 'prescription',
  // 隐私 / 权限
  'privacy', 'private', 'privately', 'location', 'gps', 'camera', 'photo',
  'photograph', 'photographer', 'contact', 'microphone', 'idfa', 'device',
  'identity', 'phone', 'telephone', 'secret', 'password', 'photography',
  // 开关 / 隐藏功能 / 审核规避（Guideline 2.3.1：不得包含隐藏或未公开的功能）
  'switch', 'toggle', 'hide', 'hidden', 'conceal', 'invisible', 'visible',
  'mask', 'cover', 'uncover', 'disguise', 'shield', 'stealth', 'flag',
  'feature', 'enable', 'enabled', 'disable', 'disabled', 'active', 'activate',
  'inactive', 'unlock', 'lock', 'gate', 'bypass', 'backdoor', 'trigger',
  'remote', 'config', 'setting', 'option', 'mode', 'status', 'review',
  'reviewer', 'audit', 'approve', 'approval', 'reject', 'block', 'filter',
  'allow', 'permit', 'grant', 'restrict', 'restriction', 'forbid', 'ban',
  'limit', 'limited', 'whitelist', 'blacklist', 'open', 'close', 'closed',
  'show', 'reveal', 'expose', 'display', 'appear', 'disappear', 'replace',
  'true', 'false', 'real', 'magic', 'trick', 'shadow', 'ghost', 'dark',
  'pretend', 'fool', 'trap', 'silent', 'control', 'command', 'signal', 'key',
  'code', 'jump', 'redirect', 'route', 'channel', 'entry', 'entrance', 'exit',
  'door', 'master', 'admin', 'super', 'region', 'country', 'zone', 'geo', 'ip',
  'check', 'inspect', 'inspection', 'detect', 'monitor', 'watch', 'scan',
  'off', 'yes', 'skip', 'pass', 'shut', 'pause', 'resume', 'suspend',
  'vanish', 'curtain', 'blind',
  // 暴力 / 武器 / 犯罪
  'kill', 'killer', 'murder', 'shoot', 'shooting', 'gun', 'rifle', 'pistol',
  'weapon', 'bomb', 'bombing', 'explode', 'missile', 'knife', 'sword', 'armed',
  'war', 'warrior', 'army', 'military', 'naval', 'troop', 'battle', 'fighter',
  'invade', 'invasion', 'terror', 'terrorist', 'violence', 'violent', 'blood',
  'dead', 'deadly', 'die', 'drown', 'fatal', 'suicide', 'abuse', 'rape',
  'steal', 'fraud', 'criminal', 'prison', 'arrest', 'police', 'cop', 'convict',
  'slavery', 'toxic', 'hostage', 'rebel', 'revolutionary', 'threaten',
  'killing', 'shot', 'slave', 'explosion', 'nuclear', 'assault', 'attack',
  'bloody', 'death', 'victim', 'crime', 'prisoner', 'jail', 'policeman',
  'terrorism', 'soldier', 'enemy', 'riot', 'wound', 'injure', 'guilt',
  'guilty', 'conviction',
  // 色情 / 成人
  'sex', 'sexy', 'sexual', 'adult', 'lover', 'affair', 'strip', 'bedroom',
  'pregnant', 'pregnancy', 'abortion', 'gay', 'naked', 'breast', 'kiss',
  // 药品 / 烟酒 / 医疗
  'drug', 'alcohol', 'beer', 'wine', 'drunk', 'tobacco', 'cigarette', 'cure',
  'vaccine', 'virus', 'epidemic', 'medical', 'medicine', 'doctor', 'hospital',
  'surgery', 'therapy', 'treatment', 'diagnosis', 'cancer', 'diabetes',
  'illness', 'injury', 'depression', 'depressed', 'anxiety', 'mental',
  'mentally', 'cocaine', 'smoke', 'pill', 'medication', 'clinic', 'clinical',
  'surgeon', 'disease', 'tumor', 'patient', 'therapist', 'diagnose',
  'symptom', 'infection', 'sick',
  // 政治 / 宗教 / 民族
  'president', 'election', 'politics', 'government', 'democracy', 'democratic',
  'republican', 'democrat', 'regime', 'nation', 'nomination', 'freedom',
  'border', 'immigrant', 'immigration', 'refugee', 'ethnic', 'racial',
  'discrimination', 'church', 'religion', 'missionary', 'devil', 'hell', 'god',
  'bible', 'islam', 'muslim', 'christianity', 'jewish', 'prayer', 'pastor',
  'temple', 'sacred', 'faith', 'protest', 'revolution', 'republic',
  'political', 'politically', 'politician', 'govern', 'governor', 'senator',
  'congressional', 'minister', 'racism', 'religious', 'pray', 'priest',
  'bishop', 'holy', 'spiritual', 'heaven',
  // 法律
  'law', 'lawsuit', 'lawyer', 'attorney', 'plaintiff', 'accusation', 'accuse',
  'court', 'courtroom', 'jury', 'sue', 'legal', 'legally', 'illegal',
  'testimony', 'testify',
};

/// 子串匹配：用于检查拼接后的整个名字（如 `bes` + `exam` 拼出 `besexam`）。
///
/// 只放不会误伤正常词的强敏感片段；`bet`、`kill`、`pay` 这类短词会误伤
/// alphabet、skill、repay，不能放这里。
const sensitiveFragments = <String>{
  'sex', 'porn', 'nude', 'nsfw', 'casino', 'gambl', 'jailbreak', 'hotfix',
  'alipay', 'wechat', 'paypal', 'bitcoin',
};

final _placeholder = RegExp(r'^\{[^{}]*\}$');
final _wordPattern = RegExp('[A-Z]?[a-z]+|[A-Z]+(?![a-z])|[0-9]+');

/// 返回 [value]（camelCase 名字或 `/a/b` 路径）命中的敏感词，没有命中返回空列表。
List<String> sensitiveHits(String value) {
  final hits = <String>{};
  for (final segment in value.split('/')) {
    if (segment.isEmpty || _placeholder.hasMatch(segment)) continue;
    for (final match in _wordPattern.allMatches(segment)) {
      final word = match[0]!.toLowerCase();
      if (sensitiveWords.contains(word)) hits.add(word);
    }
    final lower = segment.toLowerCase();
    hits.addAll(sensitiveFragments.where(lower.contains));
  }
  return hits.toList();
}

bool isSensitiveName(String value) => sensitiveHits(value).isNotEmpty;
