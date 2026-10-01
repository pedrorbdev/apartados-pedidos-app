import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Radio que comparten las tarjetas y los campos de formulario.
const BorderRadius _radioMedio = BorderRadius.all(Radius.circular(12));

/// Borde de 1px teal: separa la tarjeta blanca del fondo blanco.
const BorderSide _bordeMedio = BorderSide(color: AppColors.secondary);

/// Texto de un chip de filtro: el seleccionado se lee sobre
/// [AppColors.secondary], así que va en blanco.
///
/// `FilterChip` no consulta el `secondaryLabelStyle` del tema (solo lo hace
/// `ChoiceChip`), así que los `FilterChip` de la app pasan este estilo
/// explícitamente.
TextStyle labelChip({required bool selected}) => TextStyle(
  color: selected ? Colors.white : AppColors.secondary,
  fontWeight: FontWeight.w600,
);

/// El buscador es la única píldora de la pantalla: el resto de campos usan el
/// radio mediano del tema. Vive acá porque los seis buscadores de la app
/// comparten la forma.
const OutlineInputBorder bordeBusqueda = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(100)),
  borderSide: _bordeMedio,
);

const OutlineInputBorder bordeBusquedaFoco = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(100)),
  borderSide: BorderSide(color: AppColors.secondary, width: 2),
);

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    colorScheme: const ColorScheme.light(
      primary: AppColors.primary,
      secondary: AppColors.secondary,
      surface: AppColors.surface,
      error: AppColors.alert,
    ),
    scaffoldBackgroundColor: AppColors.surface,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
      },
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
    ),
    cardTheme: const CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: _radioMedio,
        side: _bordeMedio,
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.secondary,
      checkmarkColor: Colors.white,
      showCheckmark: false,
      side: _bordeMedio,
      shape: StadiumBorder(side: _bordeMedio),
      labelStyle: TextStyle(
        color: AppColors.secondary,
        fontWeight: FontWeight.w600,
      ),
      secondaryLabelStyle: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
    ),
    inputDecorationTheme: const InputDecorationThemeData(
      filled: true,
      fillColor: AppColors.superficieSuave,
      prefixIconColor: AppColors.secondary,
      suffixIconColor: AppColors.secondary,
      hintStyle: TextStyle(color: AppColors.secondary),
      border: OutlineInputBorder(
        borderRadius: _radioMedio,
        borderSide: _bordeMedio,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: _radioMedio,
        borderSide: _bordeMedio,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: _radioMedio,
        borderSide: BorderSide(color: AppColors.secondary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: _radioMedio,
        borderSide: BorderSide(color: AppColors.alert),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: _radioMedio,
        borderSide: BorderSide(color: AppColors.alert, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      shape: RoundedRectangleBorder(borderRadius: _radioMedio),
    ),
    textTheme: const TextTheme(
      bodyLarge: TextStyle(color: AppColors.text),
      bodyMedium: TextStyle(color: AppColors.text),
    ),
  );
}
