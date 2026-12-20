# Cambios de Codex Monitor

## 1.1.0

- La etiqueta opcional del menú muestra Business para el antiguo nombre Team. Se mantiene la comprobación estricta de la identidad y del código de plan entre la cuenta y los límites.

- Comprobación de versiones estables en GitHub voluntaria, desactivada inicialmente y al restablecer valores. El esquema 2 conserva la elección. La migración desde el esquema 1 requiere volver a activar la búsqueda si se desea. Se mantienen la consulta manual, el intervalo automático mínimo de 24 horas y un aviso por versión.
- Se distinguen una versión local superior, la coincidencia con la publicación y un error de consulta con información previa disponible. La instalación sigue siendo manual.
- El panel de bandeja usa el protocolo 4 de Windows para evitar la superposición del tooltip nativo vacío sobre la hora.
- Nueva sección **Información visible**. El plan opcional se contrasta con la cuenta y los límites sin añadir sondeos. Se retiran los datos ante un cambio de sesión entre lecturas.
- Se separan las renovaciones automáticas y los reinicios adicionales, con indicación de vencimientos parciales o desconocidos. Las restricciones mantienen su indicador aunque se oculte la explicación.
- Panel compacto de bandeja con porcentajes, barras por ventana y hora local. Se puede elegir el texto de Windows en Configuración. El modo de alto contraste conserva el texto nativo.
- Configuración local con temas del sistema, claro y oscuro, intervalos de 1, 2 y 5 minutos, visibilidad del correo, tres avisos independientes y restablecimiento de preferencias.
- Corregidos los fondos negros y el texto superpuesto al repintar las casillas de Configuración.
- Desplegables de intervalo y tema con flecha integrada y selección en verde menta. En alto contraste se usan los controles de Windows.
- Nuevo inicio sin consola mediante Windows Script Host. Se conserva el BAT alternativo. Migración de accesos directos reconocidos con confirmación.
- Se retiran los códigos de cuenta del menú, el tooltip y los avisos.
- Se evita comparar cuentas sin identificar y ciclos distintos. Los reinicios vencidos o sin confirmar se distinguen del recuento comunicado.
- Comunicación adaptada al protocolo de Codex, controles de respuesta en el diagnóstico y verificación del cierre del auxiliar.
- Menú con capacidad restante, barras, cuenta enmascarada, hora local y tiempo hasta el reinicio.
- Ventanas independientes de cinco horas y semanal. Las duraciones adicionales comunicadas por Codex se muestran por separado.
- Avisos pausables durante una hora. Los cambios de cuenta detectados y los nuevos ciclos evitan comparaciones incorrectas.
- Lecturas en segundo plano, reconexión manual y señalización de restricciones, errores y datos antiguos.
- Compatibilidad con el histórico anterior. Se registra también un cambio de fecha de reinicio aunque coincidan los porcentajes.
- El diagnóstico para compartir devuelve únicamente indicadores booleanos. La aplicación deja de solicitar el resumen de actividad que no mostraba.

## 1.0.0

Primera versión pública con icono de dos franjas, avisos, histórico local, inicio opcional con Windows y herramientas de diagnóstico.
