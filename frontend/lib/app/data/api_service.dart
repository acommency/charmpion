import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';

class ApiService extends GetxService {
  static const _storage = FlutterSecureStorage();
  late final Dio dio;
  @override
  void onInit() {
    super.onInit();
    dio = Dio(BaseOptions(
        baseUrl: const String.fromEnvironment('API_URL',
            defaultValue: 'http://10.0.2.2:3000/api/v1'),
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 12),
        headers: {'Content-Type': 'application/json'}));
    dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      final token = await _storage.read(key: 'jwt');
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
      handler.next(options);
    }, onError: (error, handler) async {
      if (error.response?.statusCode == 401) {
        await _storage.delete(key: 'jwt');
        Get.offAllNamed('/');
      }
      handler.next(error);
    }));
  }

  Future<void> saveToken(String token) =>
      _storage.write(key: 'jwt', value: token);
  Future<void> signOut() => _storage.delete(key: 'jwt');
  Future<List<dynamic>> products({String search = ''}) async =>
      (await dio.get('/products',
              queryParameters: {if (search.isNotEmpty) 'search': search}))
          .data['data'] as List<dynamic>;
  Future<Map<String, dynamic>> login(String email, String password) async {
    final r = await dio
        .post('/auth/login', data: {'email': email, 'password': password});
    await saveToken(r.data['token']);
    return Map<String, dynamic>.from(r.data['user']);
  }

  Future<Map<String, dynamic>> register(
      String name, String email, String password) async {
    final r = await dio.post('/auth/register',
        data: {'name': name, 'email': email, 'password': password});
    await saveToken(r.data['token']);
    return Map<String, dynamic>.from(r.data['user']);
  }

  Future<Map<String, dynamic>> createOrder(Map<String, dynamic> data) async =>
      Map<String, dynamic>.from((await dio.post('/orders', data: data)).data);

  Future<Map<String, dynamic>> dashboard() async =>
      Map<String, dynamic>.from((await dio.get('/admin/dashboard')).data);

  Future<Map<String, dynamic>> adminProducts(int page, String search) async =>
      Map<String, dynamic>.from((await dio.get('/admin/products',
              queryParameters: {'page': page, 'search': search}))
          .data);

  Future<List<Map<String, dynamic>>> categories() async =>
      List<Map<String, dynamic>>.from(
          (await dio.get('/categories')).data['data']);

  Future<void> saveAdminProduct(Map<String, dynamic> data, {int? id}) async {
    if (id == null) {
      await dio.post('/admin/products', data: data);
    } else {
      await dio.patch('/admin/products/$id', data: data);
    }
  }

  Future<Map<String, dynamic>> adminOrders(int page, String? status) async =>
      Map<String, dynamic>.from((await dio.get('/admin/orders',
              queryParameters: {
            'page': page,
            if (status != null) 'status': status
          }))
          .data);

  Future<Map<String, dynamic>> adminOrder(int id) async =>
      Map<String, dynamic>.from((await dio.get('/admin/orders/$id')).data);

  Future<void> updateOrderStatus(int id, String status) async {
    await dio.patch('/admin/orders/$id/status', data: {'status': status});
  }

  Future<void> confirmOrderPayment(int id) async {
    await dio.post('/admin/orders/$id/confirm-payment');
  }
}
