import 'package:expressdelivery/map_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Search Box: nombre y dirección sin repetir', () {
    final r = ExpressMapProvider.parseSearchBoxResults({
      'features': [
        {
          'geometry': {'coordinates': [-64.9056, -14.8355]},
          'properties': {
            'name': 'Edificio Central Universidad Autonoma del Beni',
            'full_address': 'Avenida 6 de Agosto 55, Trinidad, Bolivia',
          },
        },
        {
          'geometry': {'coordinates': [-64.9, -14.83]},
          'properties': {
            'name': 'Avenida 6 de Agosto 55',
            'full_address': 'Avenida 6 de Agosto 55, Trinidad, Bolivia',
          },
        },
        {'geometry': {}, 'properties': {}},
      ],
    });
    expect(r.length, 2);
    expect(r[0].label,
        'Edificio Central Universidad Autonoma del Beni, Avenida 6 de Agosto 55, Trinidad, Bolivia');
    expect(r[1].label, 'Avenida 6 de Agosto 55, Trinidad, Bolivia');
    expect(r[0].latitude, -14.8355);
  });
}
