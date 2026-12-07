abstract final class FormValidators {
  static final _personNameRegex = RegExp(r"^[A-Za-zÁÉÍÓÚÜÑáéíóúüñ\s'-]+$");
  static final _hasLetterRegex = RegExp(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]');
  static final _hasDigitRegex = RegExp(r'\d');
  static final _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static String? personName(
    String? value, {
    String fieldName = 'nombre',
  }) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Completa este campo.';
    if (_hasDigitRegex.hasMatch(text)) {
      return 'El $fieldName no puede contener números.';
    }
    if (!_personNameRegex.hasMatch(text)) {
      return 'Usa solo letras y espacios en el $fieldName.';
    }
    if (text.length < 2) {
      return 'Escribe al menos 2 letras.';
    }
    return null;
  }

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Completa este campo.';
    if (text.length < 5 || text.length > 150 || !_emailRegex.hasMatch(text)) {
      return 'Escribe un correo electrónico válido.';
    }
    return null;
  }

  static String? password(String? value, {required bool isRegister}) {
    final text = value ?? '';
    if (text.trim().isEmpty) return 'Completa este campo.';
    if (!isRegister) return null;
    if (text != text.trim()) {
      return 'La contraseña no debe tener espacios al inicio o final.';
    }
    if (text.length < 12) {
      return 'Usa al menos 12 caracteres.';
    }
    if (!_hasLetterRegex.hasMatch(text) || !_hasDigitRegex.hasMatch(text)) {
      return 'Incluye al menos una letra y un número.';
    }
    return null;
  }

  static String? address(String? value, {int minLength = 3}) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Completa este campo.';
    if (text.length < minLength) {
      return 'Escribe una dirección más detallada (mín. $minLength caracteres).';
    }
    if (!_hasLetterRegex.hasMatch(text)) {
      return 'Incluye el nombre de la calle o colonia.';
    }
    return null;
  }

  static String? productTitle(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Completa este campo.';
    if (text.length < 3) return 'Escribe al menos 3 caracteres.';
    if (!_hasLetterRegex.hasMatch(text)) {
      return 'El título debe incluir palabras descriptivas.';
    }
    return null;
  }

  static String? cardNumber(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 15 || digits.length > 16) {
      return 'Ingresa 15 o 16 dígitos de tarjeta.';
    }
    if (!_passesLuhn(digits)) {
      return 'El número de tarjeta no es válido.';
    }
    return null;
  }

  static String? cardExpiry(String? value) {
    final text = (value ?? '').trim();
    final match = RegExp(r'^(0[1-9]|1[0-2])\/(\d{2})$').firstMatch(text);
    if (match == null) return 'Usa formato MM/AA.';
    final month = int.parse(match.group(1)!);
    final year = 2000 + int.parse(match.group(2)!);
    final now = DateTime.now();
    if (year < now.year || (year == now.year && month < now.month)) {
      return 'La tarjeta está vencida.';
    }
    return null;
  }

  static String? cardCvv(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 3 || digits.length > 4) {
      return 'CVV de 3 o 4 dígitos.';
    }
    return null;
  }

  static String? speiBank(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Completa este campo.';
    if (_hasDigitRegex.hasMatch(text) || !_personNameRegex.hasMatch(text)) {
      return 'Escribe un nombre de banco válido (solo letras).';
    }
    if (text.length < 2) return 'Escribe el nombre del banco.';
    return null;
  }

  static String? speiReference(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Completa este campo.';
    if (text.length < 6) {
      return 'La referencia debe tener al menos 6 caracteres.';
    }
    return null;
  }

  static bool _passesLuhn(String digits) {
    var sum = 0;
    var doubleDigit = false;
    for (var i = digits.length - 1; i >= 0; i--) {
      var n = digits.codeUnitAt(i) - 48;
      if (doubleDigit) {
        n *= 2;
        if (n > 9) n -= 9;
      }
      sum += n;
      doubleDigit = !doubleDigit;
    }
    return sum % 10 == 0;
  }
}
