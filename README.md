# Codex Monitor · 1.2.2

Consulta desde la bandeja de Windows cuánta capacidad te queda, qué cuenta corresponde a la lectura y cuándo se reinicia cada ventana. Abre el menú con el botón derecho. Desde **Detalles** puedes revisar la última lectura y en **Estadísticas** consultar la actividad agregada de tu cuenta.

La interfaz Pizarra y azul adapta los paneles al tema y la escala de Windows. Los controles C# se compilan juntos al iniciar para reducir el consumo de memoria.

Proyecto comunitario independiente, sin afiliación ni respaldo de OpenAI. Interfaz en castellano.

<p>
  <img src="assets/screenshots/codex-monitor-menu.png" width="286" alt="Menú con cuenta enmascarada, etiqueta Business, dos ventanas y un reinicio adicional">
  <img src="assets/screenshots/codex-monitor-weekly.png" width="286" alt="Menú con una única ventana semanal">
</p>

![Panel compacto con la capacidad restante de cinco horas y semanal](assets/screenshots/codex-monitor-tray-tooltip.png)

Las capturas usan datos ficticios. Para ver la etiqueta junto al correo, activa **Configuración → Avanzada → Plan de suscripción**. El contenido depende de lo que comunique tu sesión.

## Inicio rápido

1. Necesitas Windows de escritorio, PowerShell 7 para Windows (`pwsh.exe` en PATH) y una sesión iniciada de ChatGPT/Codex con el entorno local de Codex instalado en `%LOCALAPPDATA%\OpenAI\Codex\bin`. Comprueba que puedas ver tu uso en ChatGPT.
2. Para usar la versión 1.2.2, descarga el código de la rama `main`. Si prefieres el paquete anterior, descarga [Codex-Monitor-1.2.1.zip](https://github.com/fran2k2-GH/codex-monitor/releases/download/v1.2.1/Codex-Monitor-1.2.1.zip) y su [suma SHA-256](https://github.com/fran2k2-GH/codex-monitor/releases/download/v1.2.1/Codex-Monitor-1.2.1-SHA256.txt). Compara la suma con el resultado de `Get-FileHash Codex-Monitor-1.2.1.zip -Algorithm SHA256`. Si coinciden, extrae el ZIP en una carpeta nueva y estable. Conserva juntas las carpetas `portable`, `assets` y `tools` y todos los archivos C# y PowerShell.
3. Abre `portable\iniciar-monitor.vbs` para arrancar sin consola con Windows Script Host. Si tu equipo no admite VBScript, usa `portable\iniciar-monitor.bat`, que puede mostrar una consola brevemente. Busca el icono de dos franjas en la bandeja, también entre los iconos ocultos. La primera consulta puede tardar varios segundos.
4. Abre **Configuración** para ajustar el inicio con Windows, la frecuencia, el tema, la información visible y los avisos. La comprobación automática de versiones en GitHub es **voluntaria y viene desactivada**.

**Entorno de prueba** con Windows de escritorio 10.0.26300 y PowerShell 7.7.0. El desarrollo de la actividad utiliza el contrato observado en codex-cli 0.167.0-alpha.4.1 y respuestas de ensayo. Otras combinaciones pueden requerir cambios. La detección comprueba la respuesta a `--version`. Usa instalaciones y carpetas de confianza, ya que el monitor no verifica la firma del ejecutable.

Cada lanzador utiliza `-ExecutionPolicy Bypass` solo para el proceso que ejecuta el script. Revisa los archivos antes de ejecutarlos. No hace falta instalar servicios ni cambiar la política global. Solo se permite una instancia por sesión de Windows.

## Configuración

![Configuración en tema oscuro](assets/screenshots/codex-monitor-settings.png)

[Ver el tema claro](assets/screenshots/codex-monitor-settings-light.png). Cuando no hay anchura suficiente, las secciones se apilan y admiten desplazamiento. Tab y Mayús+Tab permiten recorrerlas.

- **Actualizar cada** permite elegir 1, 2 o 5 minutos. El intervalo inicial es un minuto. **Actualizar ahora** sigue disponible en el menú.
- **Tema** sigue el sistema de forma predeterminada. También puedes elegir claro u oscuro. El alto contraste de Windows tiene preferencia. Algunos controles y la barra de título los dibuja Windows.
- En los dos desplegables, pulsa **F4** para abrir la lista, usa las flechas para recorrerla y pulsa **Intro** para elegir o **Esc** para cerrarla. **Espacio** marca o desmarca la casilla que tiene el foco.
- **General → Privacidad y consultas** controla el correo enmascarado y el permiso para consultar la actividad. El permiso empieza desactivado.
- **Avanzada** agrupa 13 opciones de visualización. **Esencial**, el perfil de una instalación nueva, incluye las ventanas de cinco horas y semana que existan, las horas de actualización y los reinicios automáticos. **Ampliado** añade el plan confirmado, otras ventanas, la reserva GPT, créditos, reinicios adicionales, motivos de restricción y el acceso a Estadísticas.
- Al cambiar cualquier elemento de presentación se activa **Personalizado**. El modo elegido no altera el correo, los avisos, las consultas, el inicio ni las actualizaciones. Los errores y restricciones importantes se indican siempre. Las franjas del icono y el histórico de capacidad siguen funcionando aunque ocultes una fila.
- **Vista previa** resume el menú y el panel con la última lectura disponible. La hora del menú y la del panel se eligen por separado. Los reinicios adicionales pueden aparecer en el menú, en Detalles o en ambos. El desplazamiento vertical permite recorrer las vistas extensas.
- **Panel visual al pasar el ratón por el icono** muestra una barra por ventana disponible y la hora de la lectura. Si prefieres texto, desmárcalo y pulsa **Guardar**. El alto contraste usa el texto de Windows.
- **Iniciar con Windows** usa un único acceso directo para tu usuario, con Windows Script Host. Si se reconoce otra instalación, marca **Actualizar el acceso de inicio con Windows**, pulsa **Guardar** y revisa las rutas antes de confirmar. Si cancelas, se conserva el acceso anterior. No se sustituye ningún enlace desconocido.
- **Avisos** permite habilitar por separado el 20 % de cinco horas, el ámbar semanal y el rojo semanal. Los tres están activados de forma predeterminada.
- **Restablecer valores** prepara los valores iniciales y desmarca el inicio de esta instalación. Pulsa **Guardar** para aplicarlos o **Cancelar** para descartarlos. Puedes usar Tab, Mayús+Tab, Intro y Esc.

Las preferencias se guardan en `%LOCALAPPDATA%\CodexMonitor\settings.json`. El estado del inicio se consulta en el acceso directo. Se reutilizan las opciones reconocidas de archivos anteriores. Si el archivo está dañado se usan los valores iniciales hasta guardar. Los archivos con un esquema posterior están protegidos frente a escritura.

![Perfil y vista previa del menú](assets/screenshots/codex-monitor-avanzada.png)

## Detalles y actividad de la cuenta

**Detalles** reutiliza la última lectura de capacidad y muestra su antigüedad. Distingue las ventanas ordinarias, la reserva GPT, el saldo de créditos, los reinicios adicionales y los avisos de restricción. Los grupos sin nombre confirmado reciben una etiqueta neutra. Se conserva el recuento de reinicios del servicio aunque falten fechas de vencimiento. El tiempo hasta un reinicio automático se calcula con el reloj local.

![Detalles de capacidad](assets/screenshots/codex-monitor-detalles.png)

En **Configuración → Avanzada**, elige **Ampliado** o marca **Ver Estadísticas**. En **General**, activa **Permitir la consulta de actividad bajo demanda** y guarda. Después abre **Estadísticas** en el menú o pulsa **Actualizar** en la ventana ya abierta. El acceso visible por sí solo no autoriza la lectura.

![Actividad de ejemplo con ceros y días sin registro](assets/screenshots/codex-monitor-actividad.png)

### Ayuda en Estadísticas

Deja el puntero sobre el nombre o el valor de un indicador para leer su explicación. También hay ayuda en el título, la fecha de consulta, el selector de periodo, el total o subtotal, la cobertura, las columnas del gráfico y su leyenda. El título y el detalle inferior explican la diferencia entre tokens y cuota.

Pulsa **F1** o **Ayuda · F1** para abrir las explicaciones. Usa las flechas para avanzar o retroceder y **Esc** para cerrar la ayuda. Con el gráfico seleccionado, sus teclas habituales vuelven a funcionar al salir de la ayuda. Las explicaciones se muestran en la propia ventana sin consultar el servicio ni renovar la caché.

![Ayuda sobre tokens acumulados con datos ficticios](assets/screenshots/codex-monitor-ayuda-actividad.png)

### Cómo leer el gráfico

El histórico de actividad puede incluir tanto ChatGPT como Codex. Los indicadores disponibles dependen de la cuenta y de la versión de Codex. Los tokens no se convierten directamente en créditos ni en porcentajes de cuota.

- El resumen de [actividad de la cuenta](https://learn.chatgpt.com/docs/app-server) conserva los tokens acumulados, el pico diario, las rachas actual y máxima en días y la mayor duración de un turno comunicada en segundos. La regla de día activo depende del servicio. El turno más largo no mide tiempo facturado. Los indicadores pueden existir sin serie diaria. «Sin dato» indica que el servicio devolvió un valor nulo, «No disponible» que omitió el campo y «0» un cero comunicado.
- La vista diaria muestra catorce fechas, la semanal ocho semanas naturales a partir del lunes y la mensual seis meses naturales. Las ventanas de 7, 30 y 90 días terminan el día anterior a la fecha de referencia. Se ofrece la de 90 si la serie se remonta al menos hasta el inicio del intervalo.
- Usa los botones laterales para navegar por bloques y pulsa sobre las barras para ver los valores. Con el gráfico seleccionado, las flechas, Inicio y Fin cambian el día o periodo. Cambiar de vista no consulta el servicio.
- Un círculo vacío representa un cero informado. Un guion indica que falta el dato. Las barras rayadas y el rótulo de subtotal señalan periodos abiertos o parciales. La cobertura cuenta días informados frente a fechas transcurridas. El proveedor puede usar otra zona de corte. Si devuelve el día siguiente, la aplicación indica la discrepancia y separa ese valor del gráfico que termina en la fecha local. El acumulado de la cuenta y el subtotal del tramo visible pueden diferir.
- Los tokens de la cuenta no equivalen a capacidad restante ni a créditos descontados. No se reparten entre conversaciones, modelos o aplicaciones. La cobertura depende del servicio.
- Solo una apertura con permiso y sin caché válida, o una actualización explícita, pueden solicitar `account/usage/read` sin identificador de hilo. Se comprueba la identidad antes y después en el mismo auxiliar. Al reabrir una serie en memoria se verifica la cuenta con una consulta de identidad sin renovar la vigencia. Con la ventana abierta, un cambio puede pasar inadvertido hasta el siguiente sondeo o hasta que el auxiliar reconozca la nueva sesión. El sondeo de límites tiene prioridad. No se consulta el perfil en segundo plano de forma periódica.
- La última serie válida se mantiene únicamente en memoria hasta 30 minutos. Se descarta si se detecta cambio de usuario, espacio o auxiliar, si se pierde la vinculación, si se oculta el acceso, al revocar el permiso o al salir. No se modifica el histórico local de porcentajes para guardar actividad. Si has cambiado de sesión, pulsa **Actualizar ahora** en el menú antes de consultar la nueva cuenta.

## Actualizaciones

En **Configuración → General → Actualizaciones**, marca **Comprobar nuevas versiones automáticamente** y pulsa **Guardar** para activarla. Al desmarcarla y guardar se detiene la programación. **Restablecer valores** la desactiva al guardar. Si faltan los ajustes, son ilegibles o pertenecen a una versión posterior, la comprobación automática permanece desactivada.

Las instalaciones con esquema 1 podían guardar la activación de fábrica y una activación voluntaria de forma idéntica. Por privacidad, la migración deja la opción desmarcada incluso si ese archivo contiene `autoUpdates=true`. Para continuar las consultas, actívala y guarda. Los esquemas 2 y 3 conservan esa decisión entre ejecuciones.

Al arrancar o activar la opción se consulta la [última publicación estable del repositorio público](https://api.github.com/repos/fran2k2-GH/codex-monitor/releases/latest) si no se ha consultado en las últimas 24 horas. Se guarda la hora de cada intento, incluso si falla. **Buscar actualizaciones ahora** funciona también con el seguimiento automático desactivado. Las búsquedas manuales respetan las esperas que indique GitHub y posponen la siguiente automática. **Actualizar ahora** en el menú sigue consultando solo el consumo.

La sección muestra la versión instalada, el resultado y la hora local del último intento. «Versión actualizada» indica coincidencia con la publicación estable. «No hay una versión más reciente» también cubre una candidata más nueva que la publicación o un resultado antiguo sin etiqueta. Si hay una versión superior, Windows recibe un aviso una sola vez por versión y el menú y Configuración permiten abrir la publicación. Ante un error o una limitación de la API se identifica aparte la última versión conocida, cuando existe. Los datos de uso siguen funcionando de forma independiente.

El monitor nunca descarga instaladores ni aplica cambios. Para actualizar, abre las [publicaciones de GitHub](https://github.com/fran2k2-GH/codex-monitor/releases), revisa las notas y elige manualmente el ZIP de producto.

## Cómo leer el monitor

- **Cuenta**. El menú muestra parte del correo solo cuando coinciden la identidad de la sesión y la referencia de la lectura. Si no puede mostrar ese correo, verás «Cuenta sin identificar». Si falta el identificador de la lectura, se muestran los porcentajes, se descarta la referencia anterior y no se generan avisos ni entradas de histórico para esa lectura.
- **Plan**. La etiqueta puede aparecer junto al correo o sola. Requiere una identidad vinculada y el mismo código reconocido en la cuenta y en el grupo principal de límites. Se omite si hay discrepancias, caducidad, una modalidad desconocida o un error. La elección de mostrar el plan se guarda localmente. El plan de la cuenta no se añade al histórico.
- **Al cambiar de cuenta o espacio**, selecciona **Actualizar ahora**. Se vuelve a conectar con Codex. Comprueba el correo enmascarado y contrasta los porcentajes con **Ajustes → Uso**. Dos correos pueden tener la misma máscara. El monitor sigue la sesión de su proceso auxiliar, que puede diferir de la ventana en primer plano. No permite cambiar de cuenta.
- **Franjas del icono**. Arriba, cinco horas. Abajo, una semana. El gris indica que esa ventana falta, que su reinicio está pendiente de confirmación, que hay un error o restricción, o que la lectura ha caducado. Las demás duraciones y la reserva GPT son opcionales.
- **Al pasar el ratón** se abre un panel compacto con las ventanas disponibles, sus porcentajes restantes y la hora local. Se cierra al retirar el puntero, renovar la lectura o abrir el menú. El icono solicita a Windows una sola ayuda emergente mediante el protocolo 4. Si el protocolo o el panel no están disponibles se usa el texto nativo. Ante errores, restricciones o datos caducados también se informa del estado en texto.
- **Barras**. Indican capacidad restante. Verde por encima del 50 %, ámbar por encima del 20 % y hasta el 50 %, rojo hasta el 20 % incluido. La fecha es local y el tiempo restante aproximado se recalcula al abrir el menú o actualizar. Una fecha vencida necesita una nueva lectura.
- **Avisos**. En cinco horas se avisa al entrar en rojo. En la semana se avisa al entrar en ámbar o rojo. Los avisos simultáneos se agrupan. La primera lectura, un cambio de cuenta detectado o un cambio de ventana establecen una nueva referencia. **Pausar avisos durante 1 h** silencia estos avisos hasta que transcurra la hora, los reanudes o cierres el programa. Las consultas y el histórico continúan.
- **Reinicio automático**. Bajo cada barra verás la fecha y hora locales y el tiempo aproximado restante cuando se conocen. La renovación de una ventana es independiente de los reinicios adicionales.
- **Créditos y reinicios adicionales**. El saldo y el recuento se muestran cuando Codex los facilita. Si falta el recuento se omite la sección. Un cero explícito indica que no quedan reinicios. Se indica si faltan fechas o si el primer vencimiento conocido procede de detalles parciales. Si vence una fecha, los datos caducan o hay una restricción, se pide confirmar la disponibilidad sin restar unidades por el reloj. Nunca se compran ni aplican reinicios.
- **Restricciones**. El motivo se muestra si está activada la explicación y Codex señala un límite de uso o gasto, créditos agotados o un límite individual o de la organización. Si el motivo falta, se desconoce o hay señales contradictorias, se indica la incertidumbre. Desactivar la explicación mantiene el aviso esencial. No se promete una hora de desbloqueo.
- **Sesión sin confirmar**. Un cambio de cuenta entre las respuestas o una sesión cerrada descarta los datos de pantalla de la lectura anterior. Ante un fallo de lectura también se retiran los datos de la sesión anterior. Se conserva el histórico.
- **Ver histórico**. Abre un resumen local en texto. Se anotan la primera referencia y los cambios de porcentaje o de fecha de reinicio de las ventanas de cinco horas y semanal. Un aumento no permite distinguir un reinicio ordinario, extraordinario o un ajuste. Los cambios exclusivos de créditos no generan entradas.

## Qué significan los límites

El monitor reconoce las etiquetas Plus, Pro, Business, Free, Go, Enterprise y Edu. [OpenAI cambió el nombre de ChatGPT Team a ChatGPT Business](https://help.openai.com/en/articles/8542115-chatgpt-business-general-faq) el 29 de agosto de 2025. El monitor muestra **Business** tanto para dos lecturas `team` como para dos lecturas `business`. Si una devuelve `team` y la otra `business`, oculta la etiqueta hasta que coincidan. [Codex distingue ambos códigos](https://github.com/openai/codex/blob/d2c035639366e0bf2c316aa2065c24aabc12bcdc/codex-rs/protocol/src/account.rs#L66-L89). La etiqueta es orientativa y no certifica condiciones de facturación, tipos de puesto ni multiplicadores.

Se ha observado el uso con cuentas Plus y Business. Otras etiquetas se han comprobado con respuestas de prueba. Según la cuenta, pueden aparecer cinco horas y semana, solo una ventana u otras duraciones. Se muestran las ventanas comunicadas por Codex. Cuando hay asignación compartida, ChatGPT y Codex pueden consumir la misma cuota.

El modelo y la tarea influyen en el consumo. El monitor no reparte el gasto por aplicación o modelo ni convierte porcentajes en mensajes, horas de trabajo o coste. El porcentaje tampoco garantiza que una operación esté permitida. Ante dudas, consulta **Ajustes → Uso** y los avisos de tu espacio.

Consulta la documentación de OpenAI sobre [uso compartido](https://help.openai.com/en/articles/20001625-understanding-chatgpt-and-codex-shared-usage-limits), [planes](https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan) y [reinicios](https://help.openai.com/en/articles/20001498-how-resets-work-in-codex).

## Privacidad

Cada búsqueda de versiones realiza una petición HTTPS a la API pública de GitHub, sin autenticación, cookies, redirecciones ni identificadores de instalación. Se utiliza un nombre de aplicación genérico. GitHub recibe los datos técnicos habituales de una conexión HTTPS, incluida la dirección IP de origen. Codex Monitor no añade correos, identificadores de cuenta, rutas, nombres de equipo ni datos de consumo a la petición. No incluye telemetría ni analítica. Abrir la publicación es una acción independiente que utiliza tu navegador.

El archivo local `%LOCALAPPDATA%\CodexMonitor\updates.json` guarda la hora de consulta, la espera de la API, el resultado, la última etiqueta conocida y su fecha, la etiqueta disponible y las versiones ya avisadas. Eliminarlo reinicia la espera y el registro de avisos. El monitor no guarda la respuesta completa de GitHub.

El monitor se comunica por entrada y salida estándar con un [servidor local de Codex](https://developers.openai.com/codex/app-server/). Codex usa su sesión y puede contactar con OpenAI. El monitor solicita los límites con la frecuencia configurada y consulta la identidad cuando existe una referencia de cuenta. El plan, los reinicios y las restricciones aprovechan esas mismas lecturas. El plan y los motivos de restricción no se guardan en disco. No abre directamente archivos de credenciales. Solicita una ubicación SQLite temporal al auxiliar y comprueba la presencia de archivos antes de consultar la cuenta. Esto no aísla todo el entorno de Codex.

El histórico queda en `%LOCALAPPDATA%\CodexMonitor\logs\usage-history.jsonl`. Incluye horas, porcentajes y, cuando existen, saldos y reinicios. Es común a las cuentas de ese usuario de Windows. No guarda el correo ni identificadores. Se conserva hasta que lo borres. La vista regenerable está en `%TEMP%\CodexMonitor\usage-history-view.txt`. Evita compartir estos archivos o capturas de la sesión real.

## Si algo falla

| Síntoma | Qué hacer |
| --- | --- |
| No aparece el icono | Comprueba los iconos ocultos. Desde PowerShell, en la carpeta extraída, ejecuta `pwsh -NoProfile -File .\portable\codex-monitor.ps1` para ver errores de inicio. |
| Codex no detectado o SQLite sin verificar | Abre y actualiza la aplicación de escritorio. Comprueba la instalación local indicada arriba. El monitor detiene la consulta si no puede verificar el directorio temporal. |
| Error, lectura parcial o sin límites | Comprueba la conexión y la sesión. Usa **Actualizar ahora**. Tras cinco minutos sin lectura válida se indican datos desactualizados. Con el intervalo de cinco minutos se admite un minuto adicional para recibir la siguiente respuesta. Nunca interpretes un hueco como consumo cero. |
| Uso restringido | Comprueba el aviso oficial de la cuenta o del espacio, incluso si queda porcentaje. |
| Acceso no reconocido o duplicado | Revisa la carpeta Inicio de tu usuario. Si conservas la copia anterior, desactiva su inicio desde esa copia. El monitor no elimina accesos ajenos. |
| Falta el histórico | Espera una lectura identificada de cinco horas o semanal y comprueba el espacio libre. |
| No llegan avisos | Verifica la pausa y los permisos de notificación de Windows. |
| Comprobación no disponible | Comprueba la conexión directa a GitHub y los permisos de escritura del directorio de ajustes. La consulta tiene un límite de diez segundos y no usa un proxy. Si GitHub limita las solicitudes, espera antes de volver a intentarlo. |

Para compartir un diagnóstico, ejecuta `pwsh -NoProfile -File .\tools\codex-monitor-diagnostic-share.ps1`. Devuelve indicadores técnicos booleanos. El diagnóstico completo `tools\codex-monitor-diagnostic.ps1` puede mostrar rutas, consumo, plan y créditos. Guárdalo en privado. Ambos prueban también la consulta de actividad de Codex.

## Actualización y desinstalación

### Desde 1.1.0 o 1.0.0

El esquema 3 conserva las opciones de 1.1.0 y utiliza Personalizado si la selección no coincide con los perfiles. Al migrar desde 1.1.0 deja la nueva consulta de actividad desactivada. No se reescribe el archivo al abrir la aplicación. Tras guardar en 1.2.0, la versión anterior tratará estos ajustes como un esquema posterior. Conserva una copia de las preferencias si necesitas volver a 1.1.0.

1. Selecciona **Salir** en el menú de la bandeja. Conserva la carpeta anterior hasta comprobar el inicio de la nueva versión.
2. Verifica y extrae el ZIP completo como se indica en **Inicio rápido**. Ejecuta `portable\iniciar-monitor.vbs` de la carpeta nueva y comprueba la primera lectura. El histórico anterior se conserva en tu perfil de Windows, sin copiarlo ni convertirlo.
3. Si usabas el inicio automático, entra en **Configuración**. Cuando se reconozca el acceso anterior, selecciona **Actualizar el acceso de inicio con Windows**, guarda y confirma las rutas. Ante un acceso no identificado o duplicado, revisa la carpeta Inicio. El monitor lo conserva sin cambios.
4. Comprueba los avisos y la información visible. La búsqueda de nuevas versiones se activa solo si la eliges. Puedes conservar la versión anterior como respaldo hasta verificar el funcionamiento de la nueva.

### Desinstalación

Desmarca **Iniciar con Windows**, guarda y selecciona **Salir**. Elimina la carpeta extraída. Si quieres borrar también los datos, elimina el histórico, las preferencias, el estado de actualizaciones y la vista temporal indicados arriba. Estos archivos son comunes a las copias del monitor de tu usuario de Windows.

## Publicar una versión futura

1. En el repositorio público, prepara y valida la versión con el mismo número en `portable/updates.ps1`, la identificación del cliente en `portable/runtime.ps1`, README y CHANGELOG. Mantén separados el código público y el material de revisión interno.
2. Prueba el ZIP extraído, calcula su SHA-256 y comprueba que solo contiene los archivos de distribución. No incluyas el ZIP de evidencias.
3. Con autorización para publicar, crea un borrador en [GitHub Releases](https://github.com/fran2k2-GH/codex-monitor/releases) sobre el commit público aprobado. Usa una etiqueta de tres componentes numéricos, por ejemplo `v1.2.0` o `1.2.0`. Adjunta el ZIP, su suma y las notas de versión.
4. Para una versión estable, desmarca la opción de versión preliminar, selecciona **Set as latest release** y publica. Los borradores, las versiones preliminares y las etiquetas con sufijos no generan avisos. Una etiqueta de Git por sí sola no crea una publicación.
5. Comprueba en la [API de publicaciones](https://docs.github.com/en/rest/releases/releases#get-the-latest-release) la etiqueta y los indicadores de borrador y versión preliminar. Desde una versión anterior con esta función, pulsa **Buscar actualizaciones ahora** y verifica el enlace y la ausencia de avisos repetidos. Consulta la [guía de GitHub](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository).

Consulta los [cambios de versión](CHANGELOG.md) y la [licencia MIT](LICENSE).
