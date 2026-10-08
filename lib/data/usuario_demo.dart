/// SPEC 22 §4.3. **Esto ya no es "el usuario que hizo esto"**: desde que existe
/// la sesión, el nombre con el que se reporta un alta sale de
/// `nombreUsuarioActual()` (`sesion.dart`), que devuelve este valor cuando no hay
/// sesión. En la práctica eso son las pruebas —y solo las pruebas—, porque sin
/// sesión no se puede dar de alta.
///
/// No se borra por dos razones: `test/validaciones_test.dart` lo importa para
/// assertar que el alta registra a esta persona, y ese assert sigue siendo el
/// correcto —con sesión real registrará a la persona real, y sin ella, a esta—.
/// El nombre `usuarioDemo` invita exactamente al error contrario, que es por lo
/// que este comentario está.
const String usuarioDemo = 'Susy Torres';
