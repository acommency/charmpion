import 'dart:async';
import 'package:dio/dio.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;
import 'package:image_picker/image_picker.dart';

const apiUrl = String.fromEnvironment('API_URL',
    defaultValue: 'http://10.0.2.2:3000/api/v1');

/// Images uploaded by the shop are stored as `/uploads/...` on the API
/// server; other images are full addresses and are used as they are.
/// The API may sit under a path (https://shop.vn/charm/api/v1) or be given
/// relative to the web page (/api/v1), so the upload path is joined to the
/// API base with its trailing /api/v1 removed.
String mediaUrl(Object? value) => mediaUrlFor(apiUrl, value);

String mediaUrlFor(String api, Object? value) {
  final url = '${value ?? ''}';
  if (!url.startsWith('/')) return url;
  final base = Uri.base.resolve(api);
  final prefix = base.path.replaceFirst(RegExp(r'/api/v1/?$'), '');
  return base.replace(path: '$prefix$url').toString();
}

class ApiService extends GetxService {
  static const _storage = FlutterSecureStorage();
  late final Dio dio;
  final user = Rxn<Map<String, dynamic>>();
  Future<void>? _googleInitialization;
  @override
  void onInit() {
    super.onInit();
    dio = Dio(BaseOptions(
        baseUrl: apiUrl,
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
        user.value = null;
      }
      handler.next(error);
    }));
    unawaited(_restoreSession());
  }

  Future<void> _restoreSession() async {
    if (await hasSession()) {
      try {
        await profile();
      } catch (_) {
        /* A network failure keeps the saved session available for retry. */
      }
    }
  }

  Future<bool> hasSession() async => (await _storage.read(key: 'jwt')) != null;
  Future<bool> requireLogin() async {
    if (await hasSession()) return true;
    await Get.toNamed('/login');
    return hasSession();
  }

  Future<void> saveToken(String token) =>
      _storage.write(key: 'jwt', value: token);
  Future<void> signOut() async {
    await _storage.delete(key: 'jwt');
    user.value = null;
    if (_googleInitialization != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }

  Future<List<dynamic>> products(
          {String search = '',
          String? category,
          String sort = 'newest',
          int? minPrice,
          int? maxPrice}) async =>
      (await dio.get('/products', queryParameters: {
        if (search.isNotEmpty) 'search': search,
        if (category != null && category.isNotEmpty) 'category': category,
        if (sort != 'newest') 'sort': sort,
        if (minPrice != null) 'min_price': minPrice,
        if (maxPrice != null) 'max_price': maxPrice,
      }))
          .data['data'] as List<dynamic>;

  Future<List<Map<String, dynamic>>> banners() async =>
      List<Map<String, dynamic>>.from((await dio.get('/banners')).data['data']);

  Future<Map<String, dynamic>> productReviews(int id) async =>
      Map<String, dynamic>.from((await dio.get('/products/$id/reviews')).data);
  Future<Map<String, dynamic>> myReview(int id) async =>
      Map<String, dynamic>.from(
          (await dio.get('/products/$id/my-review')).data);
  Future<void> saveReview(int id, int rating, String comment) async {
    await dio.post('/products/$id/reviews',
        data: {'rating': rating, 'comment': comment});
  }

  Future<List<Map<String, dynamic>>> wishlist() async =>
      List<Map<String, dynamic>>.from(
          (await dio.get('/wishlist')).data['data']);
  Future<void> addWishlist(int productId) async {
    await dio.post('/wishlist', data: {'product_id': productId});
  }

  Future<void> removeWishlist(int productId) async {
    await dio.delete('/wishlist/$productId');
  }

  Future<Map<String, dynamic>> notifications({int page = 1}) async =>
      Map<String, dynamic>.from(
          (await dio.get('/notifications', queryParameters: {'page': page}))
              .data);
  Future<int> unreadNotifications() async =>
      ((await dio.get('/notifications/unread-count')).data['unread_count']
              as num)
          .toInt();
  Future<void> markNotificationsRead({int? id}) async {
    await dio.post('/notifications/read', data: {if (id != null) 'id': id});
  }

  Future<List<Map<String, dynamic>>> cart() async =>
      List<Map<String, dynamic>>.from((await dio.get('/cart')).data['items']);
  Future<List<Map<String, dynamic>>> saveCart(
          List<Map<String, dynamic>> items) async =>
      List<Map<String, dynamic>>.from(
          (await dio.put('/cart', data: {'items': items})).data['items']);
  Future<Map<String, dynamic>> login(String email, String password) async {
    final r = await dio
        .post('/auth/login', data: {'email': email, 'password': password});
    await saveToken(r.data['token']);
    user.value = Map<String, dynamic>.from(r.data['user']);
    return user.value!;
  }

  Future<Map<String, dynamic>> register(
      String name, String email, String password) async {
    final r = await dio.post('/auth/register',
        data: {'name': name, 'email': email, 'password': password});
    await saveToken(r.data['token']);
    user.value = Map<String, dynamic>.from(r.data['user']);
    return user.value!;
  }

  Future<String> forgotPassword(String email) async =>
      '${(await dio.post('/auth/forgot-password', data: {
            'email': email
          })).data['message']}';
  Future<void> resetPassword(
      String email, String code, String newPassword) async {
    final r = await dio.post('/auth/reset-password',
        data: {'email': email, 'code': code, 'new_password': newPassword});
    await saveToken(r.data['token']);
    user.value = Map<String, dynamic>.from(r.data['user']);
  }

  Future<Map<String, dynamic>> createOrder(Map<String, dynamic> data,
          {String? key}) async =>
      Map<String, dynamic>.from((await dio.post('/orders',
              data: data,
              options:
                  Options(headers: {if (key != null) 'Idempotency-Key': key})))
          .data);

  Future<Map<String, dynamic>> config() async =>
      Map<String, dynamic>.from((await dio.get('/config')).data);
  Future<Map<String, dynamic>> product(int id) async =>
      Map<String, dynamic>.from((await dio.get('/products/$id')).data);
  Future<Map<String, dynamic>> profile() async {
    user.value = Map<String, dynamic>.from((await dio.get('/me')).data);
    return user.value!;
  }

  /// Saves the profile. [birthday] is `yyyy-MM-dd`; null clears it and
  /// clears [gender] alike, so both are always sent.
  Future<void> saveProfile(String name, String phone,
      {String? birthday, String? gender}) async {
    user.value = Map<String, dynamic>.from((await dio.patch('/me', data: {
      'name': name,
      'phone': phone,
      'birthday': birthday,
      'gender': gender,
    }))
        .data);
  }

  /// Orders per status, money spent and saved items for the profile page.
  Future<Map<String, dynamic>> accountSummary() async =>
      Map<String, dynamic>.from((await dio.get('/me/summary')).data);

  Future<void> uploadAvatar(XFile file) async {
    final form = FormData.fromMap({
      'image': MultipartFile.fromBytes(await file.readAsBytes(),
          filename: file.name),
    });
    user.value = Map<String, dynamic>.from((await dio.post('/me/avatar',
            data: form,
            options: Options(
                sendTimeout: const Duration(seconds: 60),
                receiveTimeout: const Duration(seconds: 60))))
        .data);
  }

  Future<void> removeAvatar() async {
    user.value =
        Map<String, dynamic>.from((await dio.delete('/me/avatar')).data);
  }

  Future<void> changePassword(String current, String next) async {
    await dio.post('/me/password',
        data: {'current_password': current, 'new_password': next});
    await profile();
  }

  Future<List<Map<String, dynamic>>> addresses() async =>
      List<Map<String, dynamic>>.from(
          (await dio.get('/me/addresses')).data['data']);
  Future<void> saveAddress(Map<String, dynamic> data, {int? id}) async {
    if (id == null) {
      await dio.post('/me/addresses', data: data);
    } else {
      await dio.patch('/me/addresses/$id', data: data);
    }
  }

  Future<void> deleteAddress(int id) async {
    await dio.delete('/me/addresses/$id');
  }

  Future<List<Map<String, dynamic>>> coupons() async =>
      List<Map<String, dynamic>>.from((await dio.get('/coupons')).data['data']);
  Future<Map<String, dynamic>> quote(
          List<Map<String, dynamic>> items, String code) async =>
      Map<String, dynamic>.from((await dio.post('/checkout/quote',
              data: {'items': items, 'coupon_code': code}))
          .data);
  Future<Map<String, dynamic>> orders({int page = 1, String? status}) async =>
      Map<String, dynamic>.from((await dio.get('/orders', queryParameters: {
        'page': page,
        if (status != null) 'status': status
      }))
          .data);
  Future<Map<String, dynamic>> order(int id) async =>
      Map<String, dynamic>.from((await dio.get('/orders/$id')).data);
  Future<void> cancelOrder(int id) async {
    await dio.post('/orders/$id/cancel');
  }

  Future<void> receivedOrder(int id) async {
    await dio.post('/orders/$id/received');
  }

  Future<Map<String, dynamic>> paymentLink(int id) async =>
      Map<String, dynamic>.from((await dio.post('/orders/$id/payment',
              options: Options(receiveTimeout: const Duration(seconds: 45))))
          .data);
  Future<Map<String, dynamic>> syncPayment(int id) async =>
      Map<String, dynamic>.from(
          (await dio.post('/orders/$id/payment/sync')).data);
  Future<String> _googleToken() async {
    final settings = await config();
    final id = settings['google']['web_client_id'] as String?;
    if (id == null || id.isEmpty) {
      throw Exception('Cửa hàng chưa bật liên kết Google.');
    }
    _googleInitialization ??=
        GoogleSignIn.instance.initialize(serverClientId: id);
    await _googleInitialization;
    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      throw Exception('Vui lòng sử dụng app Android để đăng nhập Google.');
    }
    final account = await GoogleSignIn.instance.authenticate();
    final token = account.authentication.idToken;
    if (token == null) {
      throw Exception('Không lấy được xác thực Google. Hãy thử lại.');
    }
    return token;
  }

  Future<void> googleLogin() async {
    final response = await dio
        .post('/auth/google', data: {'id_token': await _googleToken()});
    await saveToken(response.data['token']);
    user.value = Map<String, dynamic>.from(response.data['user']);
  }

  Future<void> linkGoogle() async {
    user.value = Map<String, dynamic>.from(
        (await dio.post('/me/google', data: {'id_token': await _googleToken()}))
            .data);
  }

  Future<void> unlinkGoogle(String password) async {
    user.value = Map<String, dynamic>.from(
        (await dio.delete('/me/google', data: {'password': password})).data);
  }

  /// Deletes the signed-in account. Password accounts confirm with their
  /// password; Google-only accounts confirm by signing in to Google again.
  Future<void> deleteAccount({String? password}) async {
    final data = user.value?['password_login_enabled'] == true
        ? {'password': password ?? ''}
        : {'id_token': await _googleToken()};
    await dio.post('/me/delete', data: data);
    await signOut();
  }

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

  Future<Map<String, dynamic>> adminOrders(int page, String? status,
          {String search = ''}) async =>
      Map<String, dynamic>.from(
          (await dio.get('/admin/orders', queryParameters: {
        'page': page,
        if (status != null) 'status': status,
        if (search.isNotEmpty) 'search': search,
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

  /// Store settings for administrators (categories, banners, vouchers,
  /// customers, reviews) under `/admin/{resource}`.
  Future<Map<String, dynamic>> adminList(String resource,
          {int page = 1, String search = ''}) async =>
      Map<String, dynamic>.from((await dio.get('/admin/$resource',
              queryParameters: {
            'page': page,
            if (search.isNotEmpty) 'search': search
          }))
          .data);
  Future<void> adminSave(String resource, Map<String, dynamic> data,
      {int? id}) async {
    if (id == null) {
      await dio.post('/admin/$resource', data: data);
    } else {
      await dio.patch('/admin/$resource/$id', data: data);
    }
  }

  /// Imports many charms or products from a spreadsheet's rows. With
  /// [dryRun] nothing is saved and the reply says what would change. A
  /// rejected import (422) still returns the reply, with its errors.
  Future<Map<String, dynamic>> adminImport(
      String resource, List<Map<String, Object?>> rows,
      {bool dryRun = false}) async {
    try {
      final response = await dio.post('/admin/$resource/import',
          data: {'rows': rows, 'dry_run': dryRun},
          options: Options(receiveTimeout: const Duration(seconds: 60)));
      return Map<String, dynamic>.from(response.data);
    } on DioException catch (error) {
      final body = error.response?.data;
      if (error.response?.statusCode == 422 && body is Map) {
        return Map<String, dynamic>.from(body);
      }
      rethrow;
    }
  }

  Future<void> adminDelete(String resource, int id) async {
    await dio.delete('/admin/$resource/$id');
  }

  Future<void> saveShipment(int id, String carrier, String code) async {
    await dio.post('/admin/orders/$id/shipment',
        data: {'carrier': carrier, 'tracking_code': code});
  }

  /// Charm Studio's charms on sale, in the admin's order.
  Future<Map<String, dynamic>> studioCatalog() async =>
      Map<String, dynamic>.from((await dio.get('/studio/catalog')).data);

  /// Uploads a product or banner photo and returns its `/uploads/...` path.
  Future<String> uploadImage(XFile file) async =>
      uploadBytes(await file.readAsBytes(), file.name);

  Future<String> uploadBytes(List<int> bytes, String filename) async {
    final form = FormData.fromMap({
      'image': MultipartFile.fromBytes(bytes, filename: filename),
    });
    final response = await dio.post('/admin/uploads',
        data: form,
        options: Options(
            sendTimeout: const Duration(seconds: 60),
            receiveTimeout: const Duration(seconds: 60)));
    return '${response.data['url']}';
  }

  Future<Map<String, dynamic>> shippingSettings() async =>
      Map<String, dynamic>.from(
          (await dio.get('/admin/settings/shipping')).data);
  Future<void> saveShippingSettings(int fee, int? freeFrom) async {
    await dio.put('/admin/settings/shipping',
        data: {'fee': fee, 'free_from': freeFrom});
  }
}
