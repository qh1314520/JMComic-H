/// 与 JMComic 移动端协议相关的固定值。
///
/// 这些常量来自对 JMComicX / JMComicPlus / jmcomic-app 的协议实现比对，
/// 并通过 2026-12 的真实接口探测确认（见 README「调研记录」）。
class JmConstants {
  const JmConstants._();

  static const appTokenSecret = '185Hcomic3PAPP7R';
  static const chapterTokenSecret = '18comicAPPContent';
  static const dataSecret = '185Hcomic3PAPP7R';
  static const domainSecret = 'diosfjckwpqpdfjkvnqQjsik';

  /// `/setting` 不可用时的回退版本号；拿到远端设置后会被 `jm3_version` 覆盖。
  static const defaultApiVersion = '2.0.30';

  static const defaultImageHost = 'https://cdn-msp3.jmapiproxy1.cc';

  static const mobileUserAgent =
      'Mozilla/5.0 (Linux; Android 9; V1938CT Build/PQ3A.190705.11211812; wv) '
      'AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 '
      'Chrome/91.0.4472.114 Safari/537.36';

  static const referer = 'https://18comic.vip/';

  static const releasePage = 'https://jmcomicvv.site/';

  /// 移动 API 域名。`DomainResolver` 会并发探测并选择最快可用的一台。
  static const apiHosts = <String>[
    'https://www.cdngwc.net',
    'https://www.cdngwc.cc',
    'https://www.cdngwc.club',
    'https://www.cdnutc.cc',
    'https://www.cdnutc.me',
    'https://www.cdnutc.club',
  ];

  /// 域名服务器；返回 AES 加密的 JSON，`Server` 字段是 API 域名列表。
  static const domainServerUrls = <String>[
    'https://rup4a04-c01.tos-ap-southeast-1.bytepluses.com/newsvr-2025.txt',
    'https://rup4a04-c02.tos-cn-hongkong.bytepluses.com/newsvr-2025.txt',
    'https://rup4a04-c03.tos-cn-beijing.bytepluses.com.cn/newsvr-2025.txt',
  ];

  /// 图片 CDN。模板下发的 `imghost` 优先，其余作为重试候选。
  static const imageHosts = <String>[
    'https://cdn-msp3.jmapiproxy1.cc',
    'https://cdn-msp.jmapiproxy1.cc',
    'https://cdn-msp2.jmapiproxy2.cc',
    'https://cdn-msp.jmapiproxy2.cc',
    'https://cdn-msp2.jmapiproxy3.cc',
    'https://cdn-msp.jmapinodeudzn.net',
    'https://cdn-msp3.jmapinodeudzn.net',
  ];

  static const scramble268850 = 268850;
  static const scramble421926 = 421926;

  static const orderLatest = 'mr';
  static const orderViews = 'mv';
  static const orderPictures = 'mp';
  static const orderLikes = 'tf';

  static const timeAll = 'a';
  static const timeToday = 't';
  static const timeWeek = 'w';
  static const timeMonth = 'm';
}

/// 分类筛选。slug 对应 `/categories/filter` 的 `c` 参数。
class JmCategory {
  const JmCategory(this.slug, this.label);

  final String slug;
  final String label;

  static const all = <JmCategory>[
    JmCategory('doujin', '同人'),
    JmCategory('hanman', '韩漫'),
    JmCategory('single', '单本'),
    JmCategory('short', '短篇'),
    JmCategory('meiman', '美漫'),
    JmCategory('doujin_cosplay', 'Cosplay'),
    JmCategory('3D', '3D'),
    JmCategory('another', '其他'),
  ];
}

class JmSort {
  const JmSort(this.value, this.label);

  final String value;
  final String label;

  static const all = <JmSort>[
    JmSort(JmConstants.orderLatest, '最新'),
    JmSort(JmConstants.orderViews, '浏览'),
    JmSort(JmConstants.orderPictures, '图片'),
    JmSort(JmConstants.orderLikes, '喜欢'),
  ];
}

class JmTimeRange {
  const JmTimeRange(this.value, this.label);

  final String value;
  final String label;

  static const all = <JmTimeRange>[
    JmTimeRange(JmConstants.timeAll, '全部'),
    JmTimeRange(JmConstants.timeToday, '今天'),
    JmTimeRange(JmConstants.timeWeek, '本周'),
    JmTimeRange(JmConstants.timeMonth, '本月'),
  ];
}
