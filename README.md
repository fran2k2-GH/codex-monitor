# Codex Monitor 1.5.0

**Monitor portable para Windows.** Consulta la cuota de Codex en la bandeja del sistema. Empieza por la [guía rápida](GUIA.md) o sigue los [pasos de instalación](#inicio-rápido). Si ya lo usas, consulta [cómo actualizar y volver a 1.3.0](#actualización-y-regreso-a-130).

**Novedades de 1.5.0** · [Copias manuales](GUIA.md) · [Entender la cuota](#estado-de-la-cuota-y-estadísticas-de-la-cuenta) · [Diagnóstico del Monitor](#diagnóstico-y-recuperación) · [Medir una fase](#marca-de-consumo) · [Proteger tus ajustes](#protección-de-la-configuración) · [Ver todos los cambios](CHANGELOG.md)

Abre el menú con el botón derecho en el icono de la bandeja de Windows. **Estado de la cuota** explica cuánta capacidad te queda y cuándo se renueva. **Estadísticas de la cuenta** muestra el uso agregado que comunica el servicio, que puede incluir tanto ChatGPT como Codex.

Para comparar el trabajo del agente principal y sus subagentes, consulta [Actividad de Codex](#actividad-local-por-agente). Solo recoge peticiones observadas en este equipo. Puede faltar actividad. La consulta de cuota funciona aunque tengas desactivados estos contadores.

| Quiero saber… | Dónde mirar | Ejemplo |
| --- | --- | --- |
| ¿Cuánta capacidad me queda? | Estado de la cuota | Un 72 % en cinco horas y un 43 % en la semana son dos límites simultáneos. No se suman. |
| ¿Qué uso registra mi cuenta? | Estadísticas de la cuenta | El gráfico puede incluir actividad de ChatGPT además de Codex. |
| ¿Cuánto consumió una tarea? | Actividad de Codex → Marcar inicio | Marca la sesión antes de empezar. Al terminar, revisa los cierres del agente y sus subagentes. |
| ¿Por qué falta una petición? | Diagnóstico del Monitor | Una cuota reciente y un receptor sin eventos pueden coexistir. |
| ¿Qué cambió ayer? | Historial de cuota o Historial de actividad | El primero registra cambios de capacidad. El segundo resume la actividad si activaste su guardado. |

Proyecto comunitario independiente, sin afiliación ni respaldo de OpenAI. Interfaz en castellano.

<p>
  <img src="assets/screenshots/codex-monitor-menu.png" width="286" alt="Menú con cuenta ficticia, plan Pro, reserva GPT, créditos y un reinicio adicional">
  <img src="assets/screenshots/codex-monitor-weekly.png" width="286" alt="Menú con una única ventana semanal">
</p>

![Panel compacto con la capacidad que queda en cada periodo](assets/screenshots/codex-monitor-tray-tooltip.png)

**Imágenes de demostración con datos ficticios.** Para ver el plan junto al correo, activa **Configuración → Avanzada → Plan de suscripción**.

## Inicio rápido

1. Necesitas Windows de escritorio, PowerShell 7 para Windows (`pwsh.exe` en PATH) y una sesión iniciada de ChatGPT/Codex con el entorno local de Codex instalado en `%LOCALAPPDATA%\OpenAI\Codex\bin`. Comprueba que puedas ver tu uso en ChatGPT.
2. Descarga el ZIP y su archivo de suma desde [Publicaciones](https://github.com/fran2k2-GH/codex-monitor/releases). Compara el resultado de `Get-FileHash .\Codex-Monitor-1.5.0.zip -Algorithm SHA256` con la suma facilitada en `Codex-Monitor-1.5.0-SHA256.txt`. Si difieren, detente. Extrae el ZIP en una carpeta nueva. Mantén juntas las carpetas `portable`, `assets` y `tools` y conserva todos sus archivos.
3. Si ya hay un monitor en el equipo, sigue el [procedimiento de relevo](#actualización-y-regreso-a-130). Para el primer inicio en un equipo sin otra copia, el lanzador es `portable\iniciar-monitor.vbs`. Si Windows no admite VBScript, `portable\iniciar-monitor.bat` puede mostrar una consola brevemente.
4. Busca el icono de la bandeja, también entre los iconos ocultos. Comprueba que el menú y la cabecera de **Configuración** muestren **Codex Monitor · 1.5.0**. Espera la primera lectura. Para consultar la cuota puedes dejar desactivadas las opciones de actividad local.

¿Faltan los porcentajes o Codex te pide «Trust»? Consulta la [ayuda para el primer arranque](#primer-arranque-en-otro-equipo).

La compatibilidad de la actividad local depende de que tu cliente admita los eventos y la conexión MCP local. La cuota y la recepción de esos eventos se comprueban por separado.

El monitor identifica el auxiliar por su respuesta a `--version` y no comprueba su firma. Usa instalaciones y carpetas de confianza.

Los dos lanzadores del Monitor utilizan `-ExecutionPolicy Bypass` solo para el proceso que ejecuta el script. Revisa los archivos antes de ejecutarlos. No hace falta instalar servicios ni cambiar la política global. Solo se permite una instancia por sesión de Windows.

## Configuración

![Configuración en tema oscuro](assets/screenshots/codex-monitor-settings.png)

[Ver el tema claro](assets/screenshots/codex-monitor-settings-light.png). Cuando no hay anchura suficiente, las secciones se apilan y admiten desplazamiento. Tab y Mayús+Tab permiten recorrerlas.

- **Actualizar la cuota cada** permite elegir 1, 2 o 5 minutos. El intervalo inicial es un minuto. **Actualizar cuota ahora** sigue disponible en el menú.
- **Tema** sigue el sistema de forma predeterminada. También puedes elegir claro u oscuro. El alto contraste de Windows tiene preferencia. Algunos controles y la barra de título los dibuja Windows.
- En los dos desplegables, pulsa **F4** para abrir la lista, usa las flechas para recorrerla y pulsa **Intro** para elegir o **Esc** para cerrarla. **Espacio** marca o desmarca la casilla que tiene el foco.
- **General → Privacidad y consultas** controla el correo enmascarado, la consulta de actividad de la cuenta y la [actividad local por agente](#actividad-local-por-agente). La actividad de cuenta y la local empiezan desactivadas y son independientes. El [historial de actividad local](#historial-de-actividad-local) requiere activar la monitorización local y dar permiso para guardar resúmenes.
- **Avanzada** agrupa 13 opciones de visualización. **Esencial**, el perfil de una instalación nueva, incluye las ventanas de cinco horas y semana que existan, las horas de actualización y los reinicios automáticos. **Ampliado** añade el plan confirmado, otras ventanas, la reserva GPT, créditos, reinicios adicionales, motivos de restricción y el acceso a **Estadísticas de la cuenta**.
- Al cambiar cualquier elemento de presentación se activa **Personalizado**. El modo elegido no altera el correo, los avisos, las consultas, el inicio ni las actualizaciones. Los errores y restricciones importantes se indican siempre. Las franjas del icono y el histórico de capacidad siguen funcionando aunque ocultes una fila.
- **Vista previa** resume el menú y el panel con la última lectura disponible. La hora del menú y la del panel se eligen por separado. Los reinicios adicionales pueden aparecer en el menú, en **Estado de la cuota** o en ambos. El desplazamiento vertical permite recorrer las vistas extensas.
- **Panel visual al pasar el ratón por el icono** muestra una barra por ventana disponible y la hora de la lectura. Si prefieres texto, desmárcalo y pulsa **Guardar**. El alto contraste usa el texto de Windows.
- **Iniciar con Windows** usa un acceso directo para tu usuario. Si aparece un aviso sobre otra instalación o un acceso no reconocido, conserva el acceso sin cambios.
- **Avisos** permite elegir cuándo recibir mensajes sin cambiar los colores del icono. En **5 horas** puedes activar por separado el ámbar (50 %) y el rojo (20 %). Por defecto, solo está activo el rojo. En **Avisos semanales según el icono**, cada fila tiene sus propias casillas. Con **Un cuadrado**, ambos avisos vienen activados y se respetan los ajustes semanales anteriores. Con **Dos franjas**, ambos vienen desactivados.
- **Restablecer valores** prepara los valores iniciales y desmarca el inicio de esta instalación. Pulsa **Guardar** para aplicarlos o **Cancelar** para descartarlos. Puedes usar Tab, Mayús+Tab, Intro y Esc.

### Protección de la configuración

**[Copias manuales y recuperación…](GUIA.md)** abre una utilidad independiente. También puedes abrir `portable\Recuperar.bat` sin iniciar el Monitor. Antes de un fallo, guarda por separado `config.toml` de `CODEX_HOME` (en su defecto `%USERPROFILE%\.codex`) y `settings.json` del Monitor. La recuperación requiere Python oficial 3.13 o posterior registrado para todos los usuarios. El lanzador independiente busca PowerShell 7 en Archivos de programa. Comprueba la ruta y confirma cada archivo. Solo admite archivos locales estables de hasta 2 MiB y comprueba su sintaxis. El almacén `%LOCALAPPDATA%\CodexMonitor-Copias` utiliza la protección de datos de la cuenta de Windows. Los procesos con acceso a esa cuenta podrían leer las copias. Se conservan hasta que decidas retirarlas.

La extracción deja el archivo **en claro** en una nueva carpeta privada. La utilidad nunca sobrescribe el original ni restablece permisos o confianza. Las copias manuales no incluyen los históricos. El botón **Guía de recuperación** del diagnóstico sigue siendo informativo.

El monitor guarda tus preferencias en `%LOCALAPPDATA%\CodexMonitor\settings.json`. Si el archivo está dañado o pertenece a una versión posterior, muestra un aviso y protege el original. Puede mostrar valores iniciales mientras el archivo sigue sin leerse. Si ves **Guardar** deshabilitado, conserva el archivo y revisa una copia válida antes de intervenir.

Antes de cambiar la integración, el monitor comprueba el `config.toml` de Codex y vuelve a leerlo para detectar cambios. Puede rechazar archivos vacíos, incompletos, de más de 4 MiB, con codificación incorrecta o con bloques modificados o duplicados. Evita editarlo a la vez desde otra aplicación. La comprobación es parcial y los dos archivos se guardan por separado. Ante un aviso, comprueba ambos.

![Configuración avanzada y vista previa del menú. Vista extendida de la zona desplazable](assets/screenshots/codex-monitor-avanzada.png)

## Estado de la cuota y estadísticas de la cuenta

**Estado de la cuota** reutiliza la última lectura y muestra su antigüedad. Cada barra indica la capacidad que queda dentro de un periodo de la suscripción. Los porcentajes de cinco horas y semana se leen por separado. El reinicio automático indica cuándo se renueva ese límite. Los créditos adicionales son un saldo aparte.

También puedes revisar otras ventanas, la reserva GPT, las restricciones y los reinicios adicionales disponibles. Los grupos sin nombre confirmado reciben una etiqueta neutra. Se conserva el recuento de reinicios informado aunque falten fechas de vencimiento. El tiempo hasta un reinicio automático se calcula con el reloj local.

**Lectura parcial** indica que algún dato recibido no se ha podido validar. Si dos reservas GPT discrepan, se omite la cifra dudosa. Si se indica un reinicio disponible y el recuento es cero, la disponibilidad queda por confirmar. El historial omite el dato contradictorio. Las demás cifras siguen siendo útiles. Si un periodo ya venció, espera una nueva lectura antes de contar con la renovación. Un **0 %** indica que se ha agotado esa capacidad. La ausencia de una cuota opcional no se interpreta como cero.

**Créditos adicionales** es el saldo comunicado por la cuenta. Los **créditos estimados** de la actividad son un cálculo local. No los restes de ese saldo para deducir un cobro.

![Estado de la cuota con tres periodos, una reserva y un saldo aparte](assets/screenshots/codex-monitor-detalles.png)

Para ver **Estadísticas de la cuenta**, elige **Ampliado** en **Configuración → Avanzada** o marca **Estadísticas de la cuenta** en **Acceso en el menú**. Activa **Permitir consultar las estadísticas de la cuenta** en **General** y guarda. Abre esa opción del menú o pulsa **Actualizar** en la ventana ya abierta. Mostrar el acceso por sí solo no autoriza la consulta.

![Estadísticas de una cuenta ficticia](assets/screenshots/codex-monitor-actividad.png)

### Ayuda en Estadísticas de la cuenta

Deja el puntero sobre el nombre o el valor de un indicador para leer su explicación. También hay ayuda en el título, la fecha de consulta, el selector de periodo, el total o subtotal, la cobertura, las columnas del gráfico y su leyenda. El título y el detalle inferior explican la diferencia entre tokens y cuota.

Pulsa **F1** o **Ayuda · F1** para abrir las explicaciones. Usa las flechas para avanzar o retroceder y **Esc** para cerrar la ayuda. Con el gráfico seleccionado, sus teclas habituales vuelven a funcionar al salir de la ayuda. Las explicaciones se muestran en la propia ventana sin consultar el servicio ni renovar la caché.

![Ayuda contextual de las estadísticas de la cuenta](assets/screenshots/codex-monitor-ayuda-actividad.png)

### Cómo leer el gráfico

El histórico de actividad puede incluir tanto ChatGPT como Codex. Los indicadores disponibles dependen de la cuenta y de la versión de Codex. Los tokens no se convierten directamente en créditos ni en porcentajes de cuota.

- El resumen de [actividad de la cuenta](https://learn.chatgpt.com/docs/app-server) conserva los tokens acumulados, el pico diario, las rachas actual y máxima en días y la mayor duración de un turno comunicada en segundos. La regla de día activo depende del servicio. El turno más largo no mide tiempo facturado. Los indicadores pueden existir sin serie diaria. «Sin dato» indica que el servicio devolvió un valor nulo, «No disponible» que omitió el campo y «0» un cero comunicado.
- La vista diaria muestra catorce fechas, la semanal ocho semanas naturales a partir del lunes y la mensual seis meses naturales. Las ventanas de 7, 30 y 90 días terminan el día anterior a la fecha de referencia. Se ofrece la de 90 si la serie se remonta al menos hasta el inicio del intervalo.
- Usa los botones laterales para navegar por bloques y pulsa sobre las barras para ver los valores. Con el gráfico seleccionado, las flechas, Inicio y Fin cambian el día o periodo. Cambiar de vista no consulta el servicio.
- Un círculo vacío representa un cero informado. Un guion indica que falta el dato. Las barras rayadas y el rótulo de subtotal señalan periodos abiertos o parciales. La cobertura cuenta días informados frente a fechas transcurridas. El proveedor puede usar otra zona de corte. Si devuelve el día siguiente, la aplicación indica la discrepancia y separa ese valor del gráfico que termina en la fecha local. El acumulado de la cuenta y el subtotal del tramo visible pueden diferir.
- Los tokens de la cuenta no equivalen a capacidad restante ni a créditos descontados. No se reparten entre conversaciones, modelos o aplicaciones. La cobertura depende del servicio.
- Solo una apertura con permiso y sin caché válida, o una actualización explícita, pueden solicitar `account/usage/read` sin identificador de hilo. Se comprueba la identidad antes y después en el mismo auxiliar. Al reabrir una serie en memoria se verifica la cuenta con una consulta de identidad sin renovar la vigencia. Con la ventana abierta, un cambio puede pasar inadvertido hasta el siguiente sondeo o hasta que el auxiliar reconozca la nueva sesión. El sondeo de límites tiene prioridad. No se consulta el perfil en segundo plano de forma periódica.
- La última serie válida se mantiene únicamente en memoria hasta 30 minutos. Se descarta si se detecta cambio de usuario, espacio o auxiliar, si se pierde la vinculación, si se oculta el acceso, al revocar el permiso o al salir. No se modifica el histórico local de porcentajes para guardar actividad. Si has cambiado de sesión, pulsa **Actualizar cuota ahora** en el menú antes de consultar la nueva cuenta.

## Actividad local por agente

Es opcional. Si solo necesitas conocer la cuota restante, déjala desactivada. El monitor seguirá funcionando como antes, sin cargar el receptor ni editar la configuración de Codex.

Para una activación nueva, sigue estos pasos solo si has decidido usar la función y tienes un respaldo privado verificado. Si vienes de 1.3.0, conserva los ajustes existentes y pasa directamente al [diagnóstico](#diagnóstico-y-recuperación).

1. En **Configuración → General → Privacidad y consultas**, marca **Monitorizar la actividad local de Codex**. Pulsa **Guardar** y revisa el aviso. Cancelar la confirmación deja los cambios sin aplicar.
2. Al aceptar se añade un bloque al `config.toml` existente en `CODEX_HOME` o, por defecto, en `%USERPROFILE%\.codex`. Incluye un servidor MCP compartido en `127.0.0.1`, un puerto local y una clave de enlace aleatorios y dos [hooks de Codex](https://learn.chatgpt.com/docs/hooks). Protege ese archivo. La integración afecta a los clientes que lo utilicen.
3. Reinicia Codex y revisa **Configuración → Hooks** en la aplicación de escritorio o usa `/hooks` en la línea de comandos. En cada equipo, Codex puede pedirte que revises dos hooks, **PreModelRequest** y **PostModelRequest**. Antes de elegir **Trust**, comprueba el origen de cada uno y que ambos llaman solo a `codex_monitor_local/cm_record` mediante `mcp_tool`. Si hay diferencias, cancela y revisa la configuración. El monitor no otorga permisos. Codex omite los hooks pendientes de confianza. Necesitas una versión que admita esos eventos, las plantillas por hilo y MCP por HTTP.
4. Abre **Actividad de Codex** en la bandeja. Los números de sesión y subagente son locales y temporales. Cada fila muestra el último modelo, el estado de la petición, la duración aproximada del último intento terminado, los tokens observados y los recuentos de errores y cancelaciones. El panel se actualiza cada segundo mientras está abierto.

![Actividad de Codex. Acumulado local de dos sesiones, con un subagente en la primera](assets/screenshots/codex-monitor-actividad-local.png)

**¿Desde cuándo se cuenta?** La cabecera muestra la fecha y la hora de la primera petición observada y el tiempo transcurrido desde entonces, incluidas las pausas. Cerrar el panel u ocultar los créditos conserva el recuento. Si pulsas **Borrar tabla**, reinicias el monitor o desactivas y vuelves a activar la función, el reloj empezará con el siguiente evento nuevo. Un cierre que llegue después del borrado cuenta en el nuevo periodo sin duración si ya no está su inicio.

En el ejemplo, la sesión 1 reúne 60.118 tokens del agente principal y 7.580 del subagente. En total suman 67.698. Los 1.000 tokens de la sesión 2 aparecen en su propia fila y quedan fuera de la medición de la sesión 1.

### Marca de consumo

1. Abre **Actividad de Codex** antes de empezar una fase de trabajo. Si al aparecer las primeras filas solo hay una sesión, el monitor la selecciona. Si hay varias, elige una fila de la sesión que te interese.
2. Pulsa **Marcar inicio**. Con esa acción empieza la medición. Cuenta los cierres posteriores de la sesión completa, incluidos los de nuevos subagentes y los de peticiones que ya estaban en curso. Una sesión puede abarcar varios encargos. Para separar mejor dos fases espera a que haya cero pendientes.
3. Alterna **Ver acumulado** y **Ver desde la marca**. El rótulo «actual» identifica la vista seleccionada. La marca solo se conserva en memoria.

En el ejemplo, la sesión 1 llevaba 45.086 tokens. Al marcar, el intervalo empieza a cero. Después se reciben dos cierres, uno del principal que ya estaba en curso y otro de un subagente nuevo. Suman 22.612 tokens desde la marca y 67.698 en el acumulado de esa sesión.

![Desde la marca. Se muestra solo la sesión elegida y sus dos cierres](assets/screenshots/codex-monitor-marca.png)

Solo puede haber una marca. Para moverla debes confirmar **Sustituir marca…**. Puedes cerrar y reabrir el panel. Al salir del monitor, detener el receptor, cambiar de periodo, borrar la tabla o perder datos por los límites de memoria, la medición se interrumpe. La marca no se guarda en el historial. Un cero es válido. Un guion indica que falta información para calcular el dato. «Varios» indica distintos modelos en los cierres del intervalo.

### Tokens y créditos

**Cómo leer los tokens.** Son unidades en las que el modelo procesa la información. Cada agente acumula lo que Codex lee por primera vez o vuelve a procesar (**Sin caché**), lo que reutiliza de una entrada guardada (**En caché**) y lo que genera (**Salida**). Las tres columnas suman el **Total de tokens**. El mismo contexto puede volver a contar en varias peticiones. Si falta el desglose de algún total, verás guiones en las tres columnas y se conservará el total comunicado.

**Créditos estimados.** En **Actividad de Codex**, marca **Mostrar consumo estimado en créditos**. La opción empieza desactivada y se recuerda al cerrar. Pulsa **Ayuda de actividad…** para consultar el cálculo. Puedes ocultar la columna sin borrar los datos.

El monitor aplica las [tarifas estándar publicadas por OpenAI](https://help.openai.com/en/articles/12642688-chatgpt-rate-card-for-plus-pro-and-business) a cada petición y suma los resultados por agente y subagente. Con GPT-6.3 Astra, multiplica los tokens sin caché por 200, los de caché por 10 y los de salida por 1.000. Suma los tres productos y divide entre un millón. Si cambia el modelo, cada petición conserva su tarifa.

En la vista desde la marca, el principal aporta (25 × 200 + 15.000 × 10 + 7 × 1.000) / 1.000.000 = 0,162 créditos estimados. El subagente aporta 0,08333. La suma es 0,24533. El resumen muestra 0,25 porque redondea después de sumar, aunque en las filas se lean 0,16 y 0,08. Un guion indica que falta el desglose o una tarifa conocida.

La estimación sirve para comparar agentes. Tu suscripción puede cubrir parte o todo ese consumo. **No equivale a la cuota real de Codex ni a los créditos cobrados.** Usa las tarifas estándar revisadas el 29 de diciembre de 2026, sin ajustes por velocidad, plan ni promociones. La [ventana de contexto](https://learn.chatgpt.com/docs/glossary) muestra cuánta información puede manejar el modelo a la vez. Si Codex resume la conversación, el espacio ocupado puede bajar y los contadores acumulados se mantienen.

**Cobertura de peticiones observadas.** La cabecera resume la tabla. Selecciona una fila para consultar sus cifras. Los eventos que nunca llegaron no se pueden contar. Los clientes que comparten la configuración pueden corresponder a distintas cuentas, planes o espacios. La identidad de la lectura de cuota no identifica al autor de esas peticiones. La tabla y el historial local no se suman a **Estadísticas de la cuenta**.

| Indicador | Qué cuenta |
| --- | --- |
| Cierres | Intentos terminados observados, incluidos errores, cancelaciones y reintentos distintos. Un turno puede contener muchos intentos. |
| Con total | Cierres cuyo total de tokens es un entero no negativo que se puede acumular. Un cero comunicado sí cuenta. |
| Desglose | Totales coherentes con entrada, caché y salida. La caché forma parte de la entrada y el razonamiento de la salida. |
| Tarifa | Cierres con tarifa de modelo conocida, aunque no haya tokens. |
| Estimables | Cierres que tienen tanto desglose válido como tarifa. Si algún total carece de uno de ellos, los créditos acumulados se muestran con un guion. |
| Pendientes | Inicios en memoria sin cierre conocido. A partir de cinco minutos sin un inicio pendiente reciente, el estado pasa a **Sin confirmar**. Un cierre posterior puede completar el recuento. |

Un **asterisco** identifica una suma parcial por cierres sin total. Si no hay ningún total válido se muestra un guion. En el acumulado, la columna de modelo indica el último observado, aunque el agente haya usado varios. La duración corresponde al último cierre si se recibió su inicio. Terminar una petición o pasar un tiempo sin actividad no implica que hayan acabado el turno, el agente o la sesión Persistent.

**Límites de memoria.** Se conservan por separado hasta 64 inicios pendientes por agente y los últimos 8.192 cierres del receptor. Los duplicados recientes se descartan incluso al borrar la tabla o retirar una sesión. Un cierre muy antiguo o repetido tras reiniciar el receptor puede volver a contar. Al retirar inicios o sesiones se avisa de que faltan filas o pendientes. Se da prioridad a conservar sesiones con peticiones abiertas.

**Coste y privacidad.** El receptor vive en el monitor, sin procesos adicionales por agente. Consume memoria y los hooks síncronos pueden añadir latencia. Solo recibe los campos seleccionados para identificar peticiones, modelo, estado y consumo. No solicita mensajes, respuestas ni texto de errores. Mantiene hasta 128 agentes en memoria y retira sesiones antiguas al alcanzar el límite. **Borrar tabla**, desactivar la opción o salir descarta los contadores en directo. Si activas el historial, los resúmenes se conservan aparte. No se recuperan eventos que el monitor no haya recibido.

**Para desactivar la actividad**, desmarca la opción, guarda y confirma. Se intenta detener la recepción y el guardado. El monitor solo retira su bloque cuando reconoce el vínculo y ha podido guardar la baja de forma segura. Si hay avisos, revisa las preferencias y cualquier bloque que quede antes de reiniciar Codex. Si no se ha guardado la decisión, al reiniciar podría volver a aplicarse la anterior.

**Salir** conserva la preferencia y la integración. Mientras el monitor esté cerrado pueden perderse eventos. Las sesiones en la nube pueden no usar los hooks locales. Evita cambiar de perfil de Codex durante la prueba.

### Diagnóstico y recuperación

Abre **Diagnóstico del Monitor…** en la bandeja o en **Configuración → General → Privacidad y consultas**. La primera línea resume la comprobación. Debajo se muestran por separado la última lectura de cuota, la actividad recibida en este equipo y el guardado del historial de actividad. Es una imagen del momento en que abres la ventana. Ciérrala y vuelve a abrirla para comprobar un cambio.

![Diagnóstico con cuota reciente, un cierre con desglose y una escritura confirmada](assets/screenshots/codex-monitor-diagnostico.png)

- **[Pendiente de recibir actividad](assets/screenshots/codex-monitor-sin-actividad.png)** puede ser normal. Tener el receptor iniciado no significa que ya haya llegado una petición.
- Un inicio puede llegar sin su cierre y un cierre puede llegar sin el total de tokens. Los cierres también incluyen errores y cancelaciones. Los contadores se refieren al acumulado local disponible, incluso si hay una marca.
- **[Guardado pendiente](assets/screenshots/codex-monitor-pendiente.png)** indica que quedan datos por escribir. La confirmación de una escritura se refiere al historial en conjunto. Por sí sola no acredita el guardado de una petición concreta.
- Si lees **Desactivación sin confirmar**, podrían seguir llegando eventos. Vuelve a guardar o sal del Monitor. Una parada confirmada en esta ejecución puede ir acompañada de **preferencias sin guardar**. Al abrir el Monitor de nuevo se puede recuperar la decisión anterior.
- Si solo desactivas el historial, el receptor puede seguir contando actividad en directo. Comprueba por separado la parada del historial y el guardado de tu elección.
- Si un porcentaje está pendiente después del reinicio o ha vencido un reinicio adicional, pulsa **Actualizar cuota ahora** para confirmar los datos.
- Si aparece [una incidencia](assets/screenshots/codex-monitor-incidencia.png), lee **Qué hacer**. La consulta de cuota puede funcionar aunque se haya detenido la recepción de actividad.

**[Datos técnicos](assets/screenshots/codex-monitor-tecnica.png)** compara el último intento de arranque con el archivo actual. La comprobación de `config.toml` es parcial. El diagnóstico no demuestra qué archivo ha cargado cada cliente ni si acepta los dos hooks.

**[Guía de recuperación](assets/screenshots/codex-monitor-guia.png)** aparece solo cuando hay instrucciones aplicables. Es informativa. No modifica archivos, restaura copias ni concede confianza. Comprueba antes el perfil de Codex, la validez del TOML y tu respaldo privado. Pulsa **Volver al resumen** para regresar.

Si falta el bloque de integración, confirma primero que la ausencia no es intencionada. Solo con los archivos revisados, sigue la guía para desactivar y volver a activar la actividad cuando lo indique. Respeta tu elección previa sobre el historial. Si el archivo está dañado, el puerto está ocupado o no reconoces un cambio, detente y conserva los originales. Durante un cambio de versión, conserva la configuración y revisa la incidencia.

### Historial de actividad local

Para comparar varios días, activa **Configuración → General → Privacidad y consultas → Guardar el historial de actividad local** y pulsa **Guardar**. La casilla solo está disponible si monitorizas la actividad local. Viene desmarcada. Se empieza a guardar con la siguiente petición, sin copiar la tabla anterior ni cambiar la configuración de Codex.

1. Abre **Historial de actividad…** desde la bandeja y elige una fecha. **Historial de cuota…** sigue mostrando los límites y saldos de la cuenta por separado.
2. La primera fila resume el día. Debajo se desglosa por periodo, sesión, agente y modelo. Al reiniciar el monitor, borrar la tabla o reactivar el guardado empieza otro periodo. Los números de sesión y subagente son locales y pueden repetirse en periodos distintos.
3. **Desde** y **Hasta** indican el primer y el último evento observados. El **Intervalo** incluye las pausas. Los intervalos de agentes que trabajan a la vez se solapan. Los tokens se asignan al día local en el que llega el resultado de la petición. Pulsa **Actualizar** para incluir los últimos datos.
4. Los créditos se estiman con las tarifas de cada modelo antes de redondear. Pueden estar cubiertos por la suscripción. Un guion indica que falta información. Los modelos sin tarifa reconocida se agrupan como **Otro**.

![Resumen diario de actividad local con datos ficticios](assets/screenshots/codex-monitor-historial-local.png)

En esta simulación, el dibujo de la ventana oculta deja en blanco el selector de fecha de Windows. La tabla corresponde al día seleccionado en el ensayo.

**Cobertura del día.** Se cuentan los cierres recibidos mientras el guardado estaba activo. Un inicio solo contribuye al intervalo. Puede aparecer una fila con cero cierres y sin tokens. Si cambia el día o el guardado, el cierre se asigna al día y periodo de recepción. No se deducen pendientes históricos. Un interrogante señala datos anteriores sin recuento de cierres. En días mixtos puedes seleccionar cada fila nueva para ver su cobertura. Un bloque ilegible se omite con aviso.

**Privacidad y conservación.** El monitor guarda resúmenes en archivos JSON en `%LOCALAPPDATA%\CodexMonitor\logs\actividad-local`. Incluyen versión de formato, horas, números locales, modelo, tokens, créditos estimados, recuentos de cobertura, errores y cancelaciones. Se guardan aunque ocultes la columna de créditos en directo. No se escriben mensajes, respuestas, instrucciones, texto de errores, correos, claves ni identificadores originales de Codex. Las cuentas que comparten el monitor también comparten este historial.

El guardado se realiza en segundo plano unos 10 segundos después de recibir actividad y al cerrar normalmente. Un cierre inesperado puede perder los últimos cambios. Si hay un error de escritura, el monitor vuelve a intentarlo y avisa de que el historial puede estar incompleto. Para limitar el uso de memoria, admite hasta 1.024 combinaciones de sesión, agente y modelo por periodo diario y hasta ocho periodos pendientes de escritura. Si se alcanza un límite, pueden faltar datos.

- **Borrar tabla** reinicia los contadores en directo y conserva el historial.
- **Desmarcar el historial y guardar** detiene el registro y mantiene el receptor y la tabla en directo. Puede terminar de guardarse un lote anterior. Se conservan los días ya escritos y el archivo de Codex queda intacto. Si hay un aviso de guardado, comprueba la decisión antes del próximo inicio.
- **Borrar historial…** pide confirmación y elimina todos los días guardados. Conserva la tabla en directo y el histórico de cuota. Si dejas el guardado activo, volverás a tener datos con la siguiente petición.

## Actualizaciones

En **Configuración → General → Actualizaciones**, pulsa **Buscar actualizaciones ahora** para comprobar la última versión estable. Si ya tienes una versión más reciente que la publicada, verás «No hay una versión más reciente». Los borradores y las versiones preliminares quedan fuera.

**Comprobar nuevas versiones automáticamente** viene desmarcado en instalaciones nuevas. Se conserva la elección de las preferencias de esquema 2 o 3. En el esquema 1 se necesita una nueva autorización porque el valor antiguo podía proceder de un ajuste predeterminado. Al restablecer valores y guardar, se desactiva la consulta automática.

Con la casilla activada, el Monitor espera al menos 24 horas desde el último intento, incluso si fue manual. La búsqueda manual puede adelantarse, salvo si GitHub ha indicado un tiempo de espera. Si hay una versión superior, el Monitor solicita un aviso una vez por versión y ofrece un enlace a GitHub. Tú decides cuándo descargarla y cambiar de carpeta.

**Actualizar cuota ahora** en la bandeja consulta la cuota. El intervalo de 1, 2 o 5 minutos se sigue aplicando a esa consulta. El monitor no instala versiones por su cuenta.

## Cómo leer el monitor

- **Cuenta**. El menú muestra parte del correo solo cuando coinciden la identidad de la sesión y la referencia de la lectura. Si no puede mostrar ese correo, verás «Cuenta sin identificar». Si falta el identificador de la lectura, se muestran los porcentajes, se descarta la referencia anterior y no se generan avisos ni entradas de histórico para esa lectura.
- **Plan**. La etiqueta puede aparecer junto al correo o sola. Requiere una identidad vinculada y el mismo código reconocido en la cuenta y en el grupo principal de límites. Se omite si hay discrepancias, caducidad, una modalidad desconocida o un error. La elección de mostrar el plan se guarda localmente. El plan de la cuenta no se añade al histórico.
- **Al cambiar de cuenta o espacio**, selecciona **Actualizar cuota ahora**. Se vuelve a conectar con Codex. Comprueba el correo enmascarado y contrasta los porcentajes con **Ajustes → Uso**. Dos correos pueden tener la misma máscara. El monitor sigue la sesión de su proceso auxiliar, que puede diferir de la ventana en primer plano. No permite cambiar de cuenta.
- **Icono**. Si la lectura completa solo incluye el límite semanal, un cuadrado muestra su color. Con dos franjas, la superior corresponde a cinco horas y la inferior a una semana. El gris indica que esa ventana falta, que su reinicio está pendiente de confirmación, que hay un error o restricción, o que la lectura ha caducado. Las demás duraciones y la reserva GPT son opcionales.
- **Al pasar el ratón** se abre un panel compacto con las ventanas disponibles, sus porcentajes restantes y la hora local. Se cierra al retirar el puntero, renovar la lectura o abrir el menú. El icono solicita a Windows una sola ayuda emergente mediante el protocolo 4. Si el protocolo o el panel no están disponibles se usa el texto nativo. Ante errores, restricciones o datos caducados también se informa del estado en texto.
- **Barras**. Indican capacidad restante. Verde por encima del 50 %, ámbar por encima del 20 % y hasta el 50 %, rojo hasta el 20 % incluido. La fecha es local y el tiempo restante aproximado se recalcula al abrir el menú o actualizar. Una fecha vencida necesita una nueva lectura.
- **[Avisos](#avisos-de-capacidad-en-windows)**. Al entrar en el color correspondiente, la notificación muestra «Capacidad de 5 horas» o «Capacidad semanal» y el porcentaje restante. El indicador conserva la escala verde, ámbar y roja. En ámbar, la «C» es ámbar y la aguja apunta al centro. En rojo, la «C» es roja y la aguja apunta a la derecha. Si coinciden ambos avisos, se agrupan bajo «Capacidad restante» y el rojo tiene prioridad. El monitor solicita a Windows la cabecera «Codex Monitor». Si Windows rechaza el espacio, prueba con «CodexMonitor».
- **Frecuencia de los avisos**. La primera lectura, un cambio de cuenta detectado o un cambio de ventana establecen una nueva referencia. **Pausar avisos durante 1 h** silencia estos avisos hasta que transcurra la hora, los reanudes o cierres el programa. Las consultas y el histórico continúan.
- **Reinicio automático**. Bajo cada barra verás la fecha y hora locales y el tiempo aproximado restante cuando se conocen. La renovación de una ventana es independiente de los reinicios adicionales.
- **Créditos y reinicios adicionales**. El saldo y el recuento se muestran cuando Codex los facilita. Si falta el recuento se omite la sección. Un cero explícito indica que no quedan reinicios. Se indica si faltan fechas o si el primer vencimiento conocido procede de detalles parciales. Si vence una fecha, los datos caducan o hay una restricción, se pide confirmar la disponibilidad sin restar unidades por el reloj. Nunca se compran ni aplican reinicios.
- **Restricciones**. El motivo se muestra si está activada la explicación y Codex señala un límite de uso o gasto, créditos agotados o un límite individual o de la organización. Si el motivo falta, se desconoce o hay señales contradictorias, se indica la incertidumbre. Desactivar la explicación mantiene el aviso esencial. No se promete una hora de desbloqueo.
- **Sesión sin confirmar**. Un cambio de cuenta entre las respuestas o una sesión cerrada descarta los datos de pantalla de la lectura anterior. Ante un fallo de lectura también se retiran los datos de la sesión anterior. Se conserva el histórico.
- **Historial de cuota…**. Abre un resumen local en texto. Se anotan la primera referencia y los cambios de porcentaje o de fecha de reinicio de las ventanas de cinco horas y semanal. Con la misma cuenta, sesión y plan confirmados, una variación de hasta un segundo respecto a la hora de reinicio de referencia no abre por sí sola una ventana nueva. Los cambios de porcentaje y los avisos siguen contando. Un aumento no permite distinguir un reinicio ordinario, extraordinario o un ajuste. Los cambios exclusivos de créditos no generan entradas.

### Avisos de capacidad en Windows

Estos cinco ejemplos de notificaciones proceden de una versión anterior con datos simulados. El porcentaje indica la capacidad que queda en cada periodo. Puedes elegir qué avisos recibir en **Configuración → General**.

**Cinco horas**

<p>
  <img src="assets/screenshots/codex-monitor-aviso-5h-50.png" width="364" alt="Aviso ámbar de cinco horas con un 50 % restante">
  <img src="assets/screenshots/codex-monitor-aviso-5h-20.png" width="364" alt="Aviso rojo de cinco horas con un 20 % restante">
</p>

**Semana**

<p>
  <img src="assets/screenshots/codex-monitor-aviso-semana-50.png" width="364" alt="Aviso semanal ámbar con un 50 % restante">
  <img src="assets/screenshots/codex-monitor-aviso-semana-20.png" width="364" alt="Aviso semanal rojo con un 20 % restante">
</p>

**Cuando coinciden los dos avisos**, el monitor muestra ambos porcentajes en una sola notificación. Si uno de los periodos está en rojo, el indicador también se muestra en rojo.

![Aviso combinado con un 50 % restante en cinco horas y un 20 % en la semana](assets/screenshots/codex-monitor-aviso-combinado.png)

## Qué significan los límites

El monitor reconoce las etiquetas Plus, Pro, Business, Free, Go, Enterprise y Edu. [OpenAI cambió el nombre de ChatGPT Team a ChatGPT Business](https://help.openai.com/en/articles/8542115-chatgpt-business-general-faq) el 29 de agosto de 2025. El monitor muestra **Business** tanto para dos lecturas `team` como para dos lecturas `business`. Si una devuelve `team` y la otra `business`, oculta la etiqueta hasta que coincidan. [Codex distingue ambos códigos](https://github.com/openai/codex/blob/d2c035639366e0bf2c316aa2065c24aabc12bcdc/codex-rs/protocol/src/account.rs#L66-L89). La etiqueta es orientativa y no certifica condiciones de facturación, tipos de puesto ni multiplicadores.

Las cuentas de los ejemplos son ficticias. Según la cuenta, pueden aparecer cinco horas y semana, solo una ventana u otras duraciones. Se muestran las ventanas comunicadas por Codex. Cuando hay asignación compartida, ChatGPT y Codex pueden consumir la misma cuota.

El modelo y la tarea influyen en el consumo. El monitor no reparte el gasto por aplicación o modelo ni convierte porcentajes en mensajes, horas de trabajo o coste. El porcentaje tampoco garantiza que una operación esté permitida. Ante dudas, consulta **Ajustes → Uso** y los avisos de tu espacio.

Consulta la documentación de OpenAI sobre [uso compartido](https://help.openai.com/en/articles/20001625-understanding-chatgpt-and-codex-shared-usage-limits), [planes](https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan) y [reinicios](https://help.openai.com/en/articles/20001498-how-resets-work-in-codex).

## Privacidad

Al buscar versiones se consulta la API pública de GitHub. GitHub recibe tu dirección IP y un identificador genérico del Monitor. La solicitud no lleva datos de cuenta, consumo ni credenciales. El estado de la consulta, las fechas, las versiones conocidas y los avisos se guardan en `%LOCALAPPDATA%\CodexMonitor\updates.json`. El monitor no incluye telemetría ni analítica.

El monitor se comunica por entrada y salida estándar con un [servidor local de Codex](https://developers.openai.com/codex/app-server/). Codex usa su sesión y puede contactar con OpenAI. El monitor solicita los límites con la frecuencia configurada y consulta la identidad cuando existe una referencia de cuenta. El plan, los reinicios y las restricciones aprovechan esas mismas lecturas. El plan y los motivos de restricción no se guardan en disco. No abre directamente archivos de credenciales. Solicita una ubicación SQLite temporal al auxiliar y comprueba la presencia de archivos antes de consultar la cuenta. Esto no aísla todo el entorno de Codex.

El histórico queda en `%LOCALAPPDATA%\CodexMonitor\logs\usage-history.jsonl`. Incluye horas, porcentajes y, cuando existen, saldos y reinicios. Es común a las cuentas de ese usuario de Windows. No guarda el correo ni identificadores. Se conserva hasta que lo borres. La vista regenerable está en `%TEMP%\CodexMonitor\usage-history-view.txt`. Evita compartir estos archivos o capturas de la sesión real.

## Si algo falla

### Primer arranque en otro equipo

1. **Comprueba qué copia está abierta.** Extraer un ZIP no sustituye al programa en ejecución. Durante un relevo, espera a confirmar la salida normal de la copia anterior antes de abrir la siguiente.
2. **Comprueba la cuota primero.** En una instalación nueva, deja desmarcada **Monitorizar la actividad local de Codex**. Si ya la usabas, puedes mantener tus ajustes. Abre Codex, comprueba la sesión y pulsa **Actualizar cuota ahora** en el monitor. El inicio del auxiliar puede tardar hasta 45 segundos. Si tu cuenta solo tiene límite semanal, ver un único cuadrado con el porcentaje semanal es normal.
3. **Si Codex pide «Trust», identifica qué está solicitando.** El monitor consulta los porcentajes mediante [`account/rateLimits/read`](https://learn.chatgpt.com/docs/app-server). La actividad por agente usa dos [hooks](https://learn.chatgpt.com/docs/hooks) de un mismo servidor local. Si solo quieres ver la cuota, no necesitas aprobar esos hooks. Si quieres ver la actividad, revisa [cómo verificar ambos antes de conceder confianza](#actividad-local-por-agente).
4. **Si aún falla, anota el mensaje exacto** del icono y si apareció antes o después de activar la actividad local. Indica si faltan los porcentajes, la tabla por agente o ambos. Evita compartir `config.toml`, archivos de sesión o capturas con datos de cuenta.

### Mensajes y soluciones

| Síntoma | Qué hacer |
| --- | --- |
| No aparece el icono | Comprueba los iconos ocultos. Si el estado del arranque es incierto, evita iniciar una segunda copia. |
| Codex no detectado o SQLite sin verificar | Abre y actualiza la aplicación de escritorio. Comprueba la instalación local indicada arriba. El monitor detiene la consulta si no puede verificar el directorio temporal. |
| Error, lectura parcial o sin límites | Comprueba la conexión y la sesión. Usa **Actualizar cuota ahora**. Tras cinco minutos sin lectura válida se indican datos desactualizados. Con el intervalo de cinco minutos se admite un minuto adicional para recibir la siguiente respuesta. Nunca interpretes un hueco como consumo cero. |
| Fallo al iniciar el auxiliar o cierre inesperado | Comprueba si Codex indica un error de configuración y consulta **Diagnóstico del Monitor…**. Si persiste, detén la prueba. |
| Abre Codex y revisa la sesión | Comprueba que has iniciado sesión en Codex en este equipo. Vuelve al monitor y pulsa **Actualizar cuota ahora**. |
| Tiempo de espera agotado al consultar Codex | Espera a que Codex termine de abrirse, comprueba la conexión y vuelve a intentarlo. Si se repite, anota si ocurre solo al arrancar. |
| Uso restringido | Comprueba el aviso oficial de la cuenta o del espacio, incluso si queda porcentaje. |
| Acceso no reconocido o duplicado | Conserva el acceso existente y revisa el aviso antes de cambiar nada. |
| Actividad de Codex vacía | Consulta **Diagnóstico del Monitor…**. Verifica si hay recepción y revisa el estado de los dos hooks. **Actualizar cuota ahora** consulta la cuota y no recupera peticiones anteriores. |
| El total supera la ventana de contexto | El total acumula todas las peticiones observadas. La ventana indica el espacio ocupado en ese momento. Un mismo texto puede contar varias veces en la tabla. |
| Falta el histórico | Espera una lectura identificada de cinco horas o semanal y comprueba el espacio libre. |
| No llegan avisos | Verifica la pausa y los permisos de notificación de Windows. |
| Comprobación no disponible o límite de GitHub | Revisa la conexión y espera antes de repetir la búsqueda. La última versión conocida puede estar desactualizada. La cuota se consulta por separado. |

Para el diagnóstico inicial usa **Diagnóstico del Monitor…**. Las herramientas de la carpeta `tools` son opcionales y hacen consultas a Codex, incluida la actividad de la cuenta. El informe completo puede contener rutas, consumo, plan y créditos. Guárdalo en privado.

## Actualización y regreso a 1.3.0

Las dos versiones comparten el formato de preferencias, el bloque de integración y los históricos. El cambio de carpeta no requiere convertir ni copiar estos datos. Cada inicio abre un periodo nuevo de actividad. La tabla en directo y la marca se quedan en la ejecución anterior.

1. **Antes del cambio**, verifica el ZIP y conserva la carpeta original de 1.3.0. Haz una copia privada y comprueba que puedes leerla. Incluye la configuración de Codex, las preferencias, el estado de actualizaciones y ambos históricos. Si usas el inicio con Windows, conserva el acceso anterior hasta verificar la nueva versión.
2. **Durante el cambio**, deja de enviar peticiones y espera a que no queden pendientes ni escrituras por confirmar. Usa **Salir** en la bandeja y espera a que se cierre la instancia anterior. Comprueba el cierre completo y verifica una copia actualizada de los datos antes de cambiar de versión. Nunca ejecutes ambas copias a la vez. Los eventos que se produzcan mientras no haya receptor pueden perderse.
3. **Abre la 1.5.0** desde la carpeta nueva y comprueba la versión y la cuota. Si ya usabas la actividad local, revisa el diagnóstico, una petición nueva y su guardado cuando el historial esté activo. Deja los ajustes, los hooks y la confianza como estaban.

   Si quieres cambiar el inicio automático, abre **Configuración**, selecciona **Actualizar el acceso de inicio con Windows**, guarda y confirma las rutas. Ante un acceso no reconocido o duplicado, conserva el original. Si prevés volver a la versión anterior, puedes mantener su acceso mientras pruebas la nueva.
4. **Para volver**, espera de nuevo al reposo y al guardado. Sal de la 1.5.0 de forma normal. Tras confirmar su cierre y conservar otra copia de los datos vigentes, abre la 1.3.0 original con esos mismos datos. Verifica la cuota, la recepción y la continuidad de los históricos. Evita restaurar una copia antigua sobre datos nuevos. Comprueba también el destino del acceso de Inicio. Una versión antigua podría no reconocer uno creado por la nueva.

Si falla el cierre, hay un aviso de escritura, falta actividad o no sabes qué versión sigue abierta, interrumpe el cambio. Conserva los archivos y solicita una revisión antes de iniciar otro proceso. Eliminar la carpeta de una versión que ya no uses no requiere borrar ningún archivo compartido.

### Desinstalación

Si es tu única instalación, desactiva primero la actividad local y el inicio con Windows, guarda y verifica el resultado. Reinicia Codex si usabas la integración. Sal del Monitor y confirma el cierre antes de retirar la carpeta. Las preferencias, los históricos, las copias protegidas y las extracciones permanecen fuera de ella. Si conservas otra versión, recuerda que comparte los datos del perfil.

Consulta los [cambios de versión](CHANGELOG.md) y la [licencia MIT](LICENSE).
