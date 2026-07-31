import 'package:flutter_test/flutter_test.dart';

import 'package:prueba1/models/curriculo_item.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('curriculo_nacional.json parsea y contiene 4 areas x 4 grados', () async {
    final curriculo = await CurriculoNacional.loadFromAsset();

    expect(curriculo.items, hasLength(16));
    expect(
      curriculo.items.map((i) => i.area).toSet(),
      containsAll({
        'personal_social',
        'matematica',
        'comunicacion',
        'ciencia_y_tecnologia',
      }),
    );

    final item = curriculo.find('matematica', '3');
    expect(item, isNotNull);
    expect(item!.competencia, 'Resuelve problemas de cantidad');
    expect(item.desempeno, isNotEmpty);

    final terceroPrimaria = curriculo.byArea('personal_social');
    expect(terceroPrimaria.map((i) => i.grado), ['3', '4', '5', '6']);
  });
}
