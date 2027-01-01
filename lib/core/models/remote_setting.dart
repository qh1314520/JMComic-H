import '../../core/constants/jm_constants.dart';
import '../../core/utils/json_utils.dart';

class RemoteSetting {
  const RemoteSetting({
    required this.apiVersion,
    required this.imageHost,
    required this.releasePage,
    required this.mainWebHost,
    required this.shunts,
  });

  final String apiVersion;
  final String imageHost;
  final String releasePage;
  final String mainWebHost;
  final List<RemoteShunt> shunts;

  factory RemoteSetting.fromJson(Map<String, dynamic> json) {
    final shunts = <RemoteShunt>[];
    final rawShunts = json['app_shunts'];
    if (rawShunts is List) {
      for (var index = 0; index < rawShunts.length; index++) {
        final item = rawShunts[index];
        if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          shunts.add(
            RemoteShunt(
              key: jString(jFirst(map, ['key', 'id']), '${index + 1}'),
              title: jString(jFirst(map, ['title', 'name']), '线路 ${index + 1}'),
            ),
          );
        }
      }
    }
    return RemoteSetting(
      apiVersion: jString(
        jFirst(json, ['jm3_version', 'version', 'api_version']),
        JmConstants.defaultApiVersion,
      ),
      imageHost: jString(
        jFirst(json, ['img_host', 'imgHost']),
        JmConstants.defaultImageHost,
      ),
      releasePage: jString(json['release_page'], JmConstants.releasePage),
      mainWebHost: jString(json['main_web_host']),
      shunts: shunts,
    );
  }
}

class RemoteShunt {
  const RemoteShunt({required this.key, required this.title});

  final String key;
  final String title;
}
