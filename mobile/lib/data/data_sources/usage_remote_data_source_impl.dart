import 'package:voxa/data/api/api_call.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/usage_remote_data_source.dart';
import 'package:voxa/data/mappers/image_mapper.dart';
import 'package:voxa/domain/models/usage.dart';

class UsageRemoteDataSourceImpl implements UsageRemoteDataSource {
  final WebServices webServices;

  UsageRemoteDataSourceImpl({required this.webServices});

  @override
  Future<Usage> usage() =>
      apiCall(() async => (await webServices.getUsage()).toUsage());
}
