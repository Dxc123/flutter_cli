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
  // —— 以下按 Apple 审核敏感词规则对整个词池逐词审读后补充 ——
  // 审核 / 评估 / 权限（补充）
  'access', 'administer', 'administrative', 'administrator', 'analyst',
  'analyze', 'appeal', 'assess', 'assessment', 'complain', 'compliance',
  'comply', 'critic', 'critical', 'criticism', 'criticize', 'detective',
  'evaluate', 'evaluation', 'exam', 'examination', 'examine', 'flip',
  'guideline', 'inquiry', 'inspector', 'investigate', 'investigation',
  'investigator', 'judge', 'judgment', 'limitation', 'maintenance', 'moderate',
  'normal', 'observation', 'observe', 'official', 'opening', 'openly',
  'permission', 'prohibit', 'rating', 'regulate', 'regulation', 'regulator',
  'regulatory', 'screening', 'sensitive', 'shelf', 'submit', 'supervisor',
  'surveillance', 'trace', 'version', 'violation',
  // 隐藏 / 匿名 / 机密（补充）
  'anonymous', 'disclose', 'egg', 'identification', 'lie', 'missing',
  'mysterious', 'secretary', 'silence', 'sneak', 'whisper',
  // 演示 / 测试 / 开发 / 占位（补充）
  'blank', 'bug', 'coming', 'commit', 'demonstrate', 'demonstration', 'deploy',
  'develop', 'developer', 'developing', 'development', 'developmental', 'draft',
  'drill', 'dump', 'engineer', 'engineering', 'example', 'experiment',
  'experimental', 'hello', 'hypothesis', 'illustrate', 'internal', 'lab',
  'laboratory', 'pilot', 'practice', 'preliminary', 'presentation',
  'programming', 'sample', 'soon', 'staff', 'stage', 'temporary',
  // 平台 / 支付 / 收益 / 金融（补充）
  'account', 'asset', 'auction', 'award', 'balance', 'benefit', 'bill', 'bond',
  'borrow', 'buck', 'card', 'cart', 'charge', 'charity', 'claim', 'commercial',
  'commission', 'commodity', 'compensation', 'contribute', 'contribution',
  'contributor', 'conversion', 'convert', 'currency', 'deposit', 'diamond',
  'donate', 'donation', 'donor', 'dough', 'earn', 'earnings', 'employ',
  'employee', 'employer', 'employment', 'envelope', 'equity', 'exchange',
  'external', 'fare', 'fire', 'fiscal', 'fund', 'funding', 'gain', 'galaxy',
  'gifted', 'gold', 'grab', 'gross', 'harmony', 'horizon', 'incentive',
  'income', 'inflation', 'interest', 'labor', 'lend', 'liability', 'line',
  'loyalty', 'market', 'marketing', 'marketplace', 'member', 'membership',
  'merchant', 'offer', 'owe', 'patron', 'pension', 'pie', 'play', 'plus',
  'portfolio', 'promotion', 'purse', 'raise', 'react', 'restore', 'retail',
  'retailer', 'revenue', 'rich', 'sales', 'saving', 'scheme', 'scholarship',
  'settlement', 'shareholder', 'snap', 'speculate', 'speculation', 'spend',
  'spending', 'split', 'sponsor', 'steam', 'stimulus', 'subsidy', 'target',
  'third', 'toll', 'trade', 'trading', 'transaction', 'transfer', 'union',
  'venture', 'web', 'welfare', 'wire', 'withdraw', 'withdrawal', 'yield',
  // 动态下发 / 代理 / 抓包 / 追踪（补充）
  'agency', 'agent', 'broker', 'capture', 'compromise', 'cookie', 'dynamic',
  'dynamics', 'escape', 'execute', 'fix', 'fixed', 'load', 'manipulate',
  'publish', 'reflection', 'repair', 'replacement', 'representative', 'reverse',
  'robot', 'shell', 'tunnel', 'virtual', 'vulnerable',
  // 未成年（补充）
  'abandon', 'adolescent', 'baby', 'barely', 'boy', 'candy', 'child',
  'childhood', 'daughter', 'doll', 'elementary', 'fifteen', 'grade',
  'grandchild', 'homework', 'infant', 'junior', 'kid', 'little', 'minor',
  'parental', 'predator', 'school', 'student', 'teen', 'teenage', 'teenager',
  'toy', 'young', 'youngster', 'youth',
  // 色情 / 低俗 / 粗口 / 辱骂（补充）
  'accompany', 'ass', 'bad', 'ball', 'banana', 'bare', 'bathroom', 'beast',
  'bed', 'behind', 'belly', 'bend', 'bind', 'blond', 'blow', 'body', 'bone',
  'bottom', 'bride', 'broad', 'bush', 'butt', 'cage', 'casual', 'chest',
  'collar', 'come', 'companion', 'conception', 'consent', 'corn', 'cow',
  'crazy', 'cream', 'curve', 'dad', 'damn', 'dancer', 'desire', 'dip', 'dirt',
  'dirty', 'discipline', 'dominant', 'dumb', 'encounter', 'explicit',
  'exposure', 'fantasy', 'fat', 'female', 'finger', 'fist', 'flash', 'flesh',
  'fluid', 'fruit', 'fucking', 'garbage', 'girlfriend', 'golden', 'harassment',
  'hard', 'head', 'heat', 'hire', 'hole', 'hormone', 'horn', 'hot', 'intimate',
  'kneel', 'lady', 'lap', 'lay', 'lip', 'love', 'married', 'meat', 'milk',
  'mount', 'mouth', 'nail', 'nasty', 'nurse', 'nut', 'oral', 'organ',
  'orientation', 'package', 'pant', 'performer', 'pickup', 'pig', 'pink',
  'pleasure', 'poke', 'pop', 'position', 'pound', 'rack', 'rat', 'raw', 'rear',
  'ridiculous', 'rim', 'rod', 'rub', 'rubber', 'sack', 'scandal', 'score',
  'screw', 'servant', 'shame', 'shit', 'shove', 'shower', 'skin', 'skirt',
  'spit', 'spread', 'stiff', 'straight', 'streak', 'stroke', 'stupid', 'suck',
  'sugar', 'swallow', 'swear', 'swing', 'tail', 'thigh', 'throat', 'tight',
  'toilet', 'tongue', 'tool', 'toss', 'touch', 'trash', 'tube', 'ugly',
  'violate', 'waist', 'wet', 'whip', 'wolf', 'wood',
  // 赌博 / 抽奖 / 竞猜（补充）
  'chance', 'chip', 'contest', 'dealer', 'deck', 'draw', 'guess', 'horse',
  'mystery', 'pool', 'pot', 'prediction', 'roll', 'scratch', 'spin', 'stake',
  'ticket', 'treasure', 'wheel', 'win', 'winner',
  // 毒品 / 烟酒（补充）
  'acid', 'ash', 'bar', 'barrel', 'chamber', 'chemical', 'chronic', 'crystal',
  'dose', 'drink', 'drinking', 'gear', 'glass', 'grass', 'herb', 'high', 'ice',
  'joint', 'lean', 'mushroom', 'needle', 'party', 'pipe', 'possession',
  'powder', 'recovery', 'rehabilitation', 'silk', 'slam', 'snow', 'spirit',
  'strain', 'trip', 'weed',
  // 宗教（补充）
  'angel', 'belief', 'bless', 'blessing', 'cemetery', 'condemn', 'confess',
  'cross', 'devote', 'divine', 'doctrine', 'evil', 'fate', 'grace', 'ministry',
  'miracle', 'mission', 'parish', 'praise', 'preach', 'proclaim', 'retreat',
  'ritual', 'secular', 'sin', 'soul', 'spell', 'suffering', 'theological',
  'theology', 'witness',
  // 政治 / 种族 / 肤色（补充）
  'activist', 'administration', 'agenda', 'alien', 'alliance', 'ally',
  'ambassador', 'appoint', 'assembly', 'authority', 'autonomy', 'ballot',
  'black', 'brown', 'campaign', 'candidate', 'chairman', 'citizenship', 'civic',
  'civil', 'civilian', 'coalition', 'colonial', 'colony', 'commissioner',
  'concentration', 'conflict', 'conservative', 'conspiracy', 'constitution',
  'constitutional', 'controversial', 'controversy', 'corruption', 'coup',
  'debate', 'dictate', 'diplomat', 'diplomatic', 'diversity', 'elect', 'empire',
  'enact', 'endorse', 'equality', 'exotic', 'federal', 'feminist', 'foreigner',
  'gender', 'hate', 'homeland', 'ideological', 'ideology', 'independence',
  'independent', 'indigenous', 'intervention', 'judicial', 'jungle', 'justice',
  'king', 'lawmaker', 'left', 'legislation', 'legislative', 'legislator',
  'legislature', 'legitimate', 'liberal', 'liberty', 'lobby', 'majority',
  'mandate', 'mayor', 'minority', 'monkey', 'movement', 'municipal', 'national',
  'native', 'nominee', 'occupy', 'poll', 'presidency', 'presidential', 'pride',
  'progressive', 'prosecution', 'prosecutor', 'province', 'race', 'radical',
  'reform', 'refuge', 'resistance', 'sanction', 'sovereignty', 'stereotype',
  'strike', 'tank', 'territory', 'treaty', 'tribal', 'tribe', 'turkey', 'vote',
  'voter',
  // 暴力 / 死亡 / 武器 / 犯罪（补充）
  'accident', 'aggression', 'aggressive', 'allegation', 'alleged', 'allegedly',
  'arm', 'arrow', 'beat', 'blade', 'blast', 'boom', 'brutal', 'bullet', 'bury',
  'casualty', 'chop', 'combat', 'commander', 'confrontation', 'cruel',
  'dangerous', 'defendant', 'destroy', 'destruction', 'devastating', 'disaster',
  'disturbing', 'dying', 'earthquake', 'eliminate', 'evidence', 'execution',
  'fear', 'fighting', 'flame', 'funeral', 'gang', 'grave', 'grief', 'hang',
  'hit', 'horrible', 'horror', 'hostile', 'human', 'hunting', 'hurricane',
  'hurt', 'inmate', 'magazine', 'marine', 'mine', 'monster', 'mortality',
  'offense', 'officer', 'painful', 'patrol', 'penalty', 'punch', 'punishment',
  'radiation', 'rage', 'recruit', 'scared', 'scary', 'scream', 'sentence',
  'skull', 'suffer', 'suspect', 'suspicion', 'suspicious', 'threat', 'traffic',
  'tragedy', 'tragic', 'veteran', 'widow', 'wrist',
  // 医疗 / 疾病（补充）
  'bacteria', 'cholesterol', 'physician', 'syndrome',
  // 其他：与上述类别同根或同类（补充）
  'actress', 'amendment', 'bath', 'boyfriend', 'burn', 'camp', 'club',
  'conceive', 'confession', 'confront', 'constitute', 'crash', 'custody',
  'dancing', 'deputy', 'disability', 'disorder', 'divorce', 'dominate',
  'drawing', 'embrace', 'enforce', 'enforcement', 'extreme', 'fight', 'fishing',
  'force', 'fortune', 'girl', 'harm', 'hotel', 'hug', 'hunt', 'hunter',
  'husband', 'intelligence', 'jurisdiction', 'juror', 'kick', 'locate',
  'nightmare', 'offender', 'offensive', 'offering', 'opposition', 'pain',
  'peasant', 'plea', 'plead', 'pole', 'punish', 'rally', 'resist', 'revelation',
  'rip', 'rope', 'ruling', 'sacrifice', 'scare', 'seize', 'slap', 'speed',
  'statute', 'stimulate', 'substance', 'tournament', 'trauma', 'verdict',
  'voting', 'white', 'wife', 'yellow',
};

/// 子串匹配：用于检查拼接后的整个名字（如 `bes` + `exam` 拼出 `besexam`）。
///
/// 只放不会误伤正常词的强敏感片段；`bet`、`kill`、`pay` 这类短词会误伤
/// alphabet、skill、repay，不能放这里（`tit`、`anal`、`hell` 同理）。
/// `rape` 只会排除词池里的 grape，可以接受。
const sensitiveFragments = <String>{
  'sex', 'porn', 'nude', 'nsfw', 'casino', 'gambl', 'jailbreak', 'hotfix',
  'alipay', 'wechat', 'paypal', 'bitcoin',
  // 粗口 / 辱骂 / 性器官：拼接后（如 push + item → pushitem）也不能出现
  'fuck', 'shit', 'cunt', 'nigg', 'nazi', 'whore', 'slut', 'bitch', 'rape',
  'penis', 'vagin',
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
