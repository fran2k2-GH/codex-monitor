# Cambios de Codex Monitor

## 1.5.0

- **Estado de la cuota** separa capacidad, reservas, reinicios y créditos adicionales. Las lecturas parciales conservan las ventanas válidas y excluyen del histórico las cifras contradictorias. Se tolera hasta un segundo de variación del reinicio con el mismo contexto confirmado.
- **Estadísticas de la cuenta** distingue el uso agregado de la actividad observada en el equipo. **Marcar inicio** mide una sesión y sus subagentes desde un punto elegido sin perder el acumulado. Se aclaran la cobertura y los créditos estimados.
- **Diagnóstico del Monitor** distingue consulta, recepción, cierres y guardado. Incluye datos técnicos y una guía de recuperación. Al desactivar la actividad se indica si no se pudo confirmar la parada o guardar la decisión.
- Se protegen las preferencias dañadas o de versiones futuras y se comprueba la configuración de Codex antes de escribir. Las [copias manuales protegidas](GUIA.md) permiten extraer cada archivo por separado incluso sin iniciar el Monitor.
- Mejoran el tamaño de las ventanas, el teclado, la selección y las ayudas accesibles. Se mantienen los formatos de 1.3.0 y la elección de búsqueda de versiones. Se reconoce el lanzador de la 1.3.0 pública para actualizar el acceso de Inicio con confirmación.

## 1.3.0

### Actividad local e historial

- **Actividad local** permite comparar el agente principal y sus subagentes. La tabla muestra el modelo, el estado, la duración aproximada del último intento, los errores y las cancelaciones. Se actualiza automáticamente y conserva la selección del agente.
- La tabla separa los tokens de entrada sin caché, los de entrada en caché y los de salida. La columna opcional **Créditos estimados** usa la tarifa de cada petición y recuerda si quieres verla. La suscripción puede cubrir el consumo. La estimación no indica cuánto se ha cobrado.
- La cabecera indica cuándo empezó el recuento y cuánto tiempo ha pasado, incluidas las pausas. Al borrar la tabla, el reloj espera a la siguiente petición.
- **Historial de actividad** permite consultar resúmenes diarios por periodo, sesión, agente y modelo sin guardar conversaciones. Se puede borrar el historial sin afectar a la tabla en directo ni al histórico de cuota. La ventana reserva espacio para la barra vertical de modo que la columna **Canceladas** siga visible cuando hay suficientes filas y espacio en pantalla.
- La cobertura distingue los cierres observados, los totales disponibles, los desgloses, las tarifas conocidas y los intentos estimables. Un asterisco señala las sumas parciales. Los registros antiguos sin recuento de cierres conservan la indicación de cobertura desconocida.
- El receptor conserva por separado los inicios pendientes y los cierres recientes para evitar duplicados. El historial mantiene la precisión decimal y aísla los fallos de escritura por periodo.

### Privacidad y conexión

- La actividad local y el guardado del historial son opcionales y vienen desactivados. La integración usa un receptor MCP local y requiere confirmar los cambios en la configuración de Codex. La cuota y la actividad de la cuenta se consultan por separado.
- El monitor avisa si el bloque de integración desaparece o cambia. Al retirarlo protege las secciones y los cambios de terceros. La ayuda explica cómo revisar los dos hooks en otro equipo.
- El inicio del auxiliar admite hasta 45 segundos de espera. Se distinguen la falta de sesión, el fallo de inicio y el cierre inesperado del auxiliar.

### Bandeja, avisos e inicio con Windows

- Si solo hay límite semanal, la bandeja muestra un cuadrado. Los avisos semanales del 50 % y del 20 % vienen activados para un cuadrado y desactivados para dos franjas. Cada aviso se puede ajustar por separado.
- Los avisos de capacidad indican el periodo y el porcentaje restante. En la ventana de cinco horas se puede activar el aviso del 50 % y se mantiene activo por defecto el del 20 %. El indicador tricolor da prioridad al rojo si coinciden dos niveles.
- Se corrige el aviso «Error de lectura» que Windows podía conservar en el icono tras recuperarse la lectura. También se corrige la apertura de las dos vistas de actividad local en alto contraste.
- Al cambiar de carpeta se reconoce el acceso de inicio de las versiones 1.2.1 y 1.2.2. El monitor pide confirmación antes de sustituirlo.

## 1.2.2

- Detalles, Estadísticas y Configuración ya no aparecen en la barra de tareas. Puedes volver a abrir los paneles desde la bandeja del sistema.

## 1.2.1

- El distintivo Pro vuelve a mostrarse cuando la cuenta y los límites de Codex identifican el plan como `prolite`.

## 1.2.0

- La interfaz Pizarra y azul adapta el contenido a la escala de cada monitor. Configuración avanzada reúne 13 opciones, los perfiles Esencial, Ampliado y Personalizado y una vista previa del menú y del panel.
- Detalles ajusta su altura a las ventanas de capacidad, las reservas, el saldo, las restricciones y los reinicios disponibles. Cada plan muestra los datos que comunica Codex.
- Estadísticas muestra los tokens acumulados, el pico diario, las rachas y la duración máxima de un turno. Las vistas diarias, semanales y mensuales indican la cobertura y distinguen los días sin registro, los ceros y los periodos abiertos o parciales.
- Las ayudas se abren al pasar el puntero o pulsar F1. Usa las flechas para recorrerlas y Esc para cerrarlas.
- La actividad se consulta bajo demanda con permiso explícito. La caché permanece en memoria hasta 30 minutos y se comprueba la identidad antes de reutilizarla. La disponibilidad varía según la cuenta y la versión de Codex. El histórico puede incluir ChatGPT y Codex. Los tokens no equivalen directamente a créditos ni a porcentajes de cuota.
- Los controles C# se compilan juntos al arrancar para reducir el consumo de memoria sin añadir binarios. El lanzador BAT alternativo solicita a Windows que oculte PowerShell.
- La actualización conserva las preferencias de 1.1.0 y el histórico de capacidad. La consulta de actividad empieza desactivada. El acceso de inicio reconocido se puede actualizar con confirmación.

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
