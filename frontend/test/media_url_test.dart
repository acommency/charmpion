import 'package:flutter_test/flutter_test.dart';
import 'package:charmpion/app/data/api_service.dart';

void main() {
  test('uploaded images follow the API address, including a path prefix', () {
    expect(mediaUrlFor('http://10.0.2.2:3000/api/v1', '/uploads/a.png'),
        'http://10.0.2.2:3000/uploads/a.png');
    expect(mediaUrlFor('https://shop.vn/charm/api/v1/', '/uploads/a.png'),
        'https://shop.vn/charm/uploads/a.png');
    expect(mediaUrlFor('https://shop.vn/api/v1', 'https://cdn.vn/b.jpg'),
        'https://cdn.vn/b.jpg');
    expect(mediaUrlFor('https://shop.vn/api/v1', null), '');
  });

  test('a relative API address does not throw', () {
    expect(mediaUrlFor('/api/v1', '/uploads/a.png'), endsWith('/uploads/a.png'));
  });
}
