# Codex Monitor · 1.3.0

**Versión estable para Windows.** Si ya usas la 1.3.0 RC1 o RC2, sigue los [pasos de actualización manual](#desde-130-rc1-o-rc2). Conserva tu copia anterior hasta comprobar que la nueva lee la cuota.

Consulta desde la bandeja de Windows cuánta capacidad te queda, qué cuenta corresponde a la lectura y cuándo se reinicia cada ventana. Abre el menú con el botón derecho. Desde **Detalles** puedes revisar la última lectura y en **Estadísticas** consultar la actividad agregada de tu cuenta.

Si quieres comparar el trabajo del agente principal y sus subagentes, activa [Actividad local por agente](#actividad-local-por-agente). Verás los tokens de cada uno y podrás mostrar una estimación en créditos. Para consultar la cuota disponible basta con el menú de la bandeja.

La interfaz Pizarra y azul adapta los paneles al tema y la escala de Windows. Los controles C# se compilan juntos al iniciar. El receptor de actividad local solo se carga si activas la opción.

Proyecto comunitario independiente, sin afiliación ni respaldo de OpenAI. Interfaz en castellano.

<p>
  <img src="assets/screenshots/codex-monitor-menu.png" width="286" alt="Menú con cuenta enmascarada, etiqueta Business, dos ventanas y un reinicio adicional">
  <img src="assets/screenshots/codex-monitor-weekly.png" width="286" alt="Menú con una única ventana semanal">
</p>

![Panel compacto con la capacidad restante de cinco horas y semanal](assets/screenshots/codex-monitor-tray-tooltip.png)

Las capturas usan datos ficticios. Para ver la etiqueta junto al correo, activa **Configuración → Avanzada → Plan de suscripción**. El contenido depende de lo que comunique tu sesión.

## Inicio rápido

1. Necesitas Windows de escritorio, PowerShell 7 para Windows (`pwsh.exe` en PATH) y una sesión iniciada de ChatGPT/Codex con el entorno local de Codex instalado en `%LOCALAPPDATA%\OpenAI\Codex\bin`. Comprueba que puedas ver tu uso en ChatGPT.
2. Compara el resultado de `Get-FileHash Codex-Monitor-1.3.0.zip -Algorithm SHA256` con la suma del archivo `Codex-Monitor-1.3.0-SHA256.txt`. Si coinciden, extrae el ZIP en una carpeta nueva y estable. Conserva juntas las carpetas `portable`, `assets` y `tools` y todos los archivos C# y PowerShell. También puedes probar la carpeta del código fuente.
3. Abre `portable\iniciar-monitor.vbs` para arrancar sin consola con Windows Script Host. Si tu equipo no admite VBScript, usa `portable\iniciar-monitor.bat`, que puede mostrar una consola brevemente. Busca el cuadrado o las dos franjas en la bandeja, también entre los iconos ocultos. La primera consulta puede tardar varios segundos.
4. Abre **Configuración** para ajustar el inicio con Windows, la frecuencia, el tema, la información visible y los avisos. La comprobación automática de versiones en GitHub es **voluntaria y viene desactivada**.

¿Faltan los porcentajes o Codex te pide «Trust»? Consulta la [ayuda para el primer arranque](#primer-arranque-en-otro-equipo).

**Entorno comprobado.** En Windows 10.0.26300 con PowerShell 7.7.0 se verificaron los lanzadores, la bandeja, la consulta de cuota con una sesión iniciada y la recepción de actividad del agente principal y de un subagente. El auxiliar de escritorio utilizado fue `codex-cli 0.167.0-alpha.3.2`. La compatibilidad con otros clientes y versiones depende de su soporte para los eventos y la conexión MCP local.

El monitor identifica el auxiliar por su respuesta a `--version` y no comprueba su firma. Usa instalaciones y carpetas de confianza.

Cada lanzador utiliza `-ExecutionPolicy Bypass` solo para el proceso que ejecuta el script. Revisa los archivos antes de ejecutarlos. No hace falta instalar servicios ni cambiar la política global. Solo se permite una instancia por sesión de Windows.

## Configuración

![Configuración en tema oscuro](assets/screenshots/codex-monitor-settings.png)

[Ver el tema claro](assets/screenshots/codex-monitor-settings-light.png). Cuando no hay anchura suficiente, las secciones se apilan y admiten desplazamiento. Tab y Mayús+Tab permiten recorrerlas.

- **Actualizar cada** permite elegir 1, 2 o 5 minutos. El intervalo inicial es un minuto. **Actualizar ahora** sigue disponible en el menú.
- **Tema** sigue el sistema de forma predeterminada. También puedes elegir claro u oscuro. El alto contraste de Windows tiene preferencia. Algunos controles y la barra de título los dibuja Windows.
- En los dos desplegables, pulsa **F4** para abrir la lista, usa las flechas para recorrerla y pulsa **Intro** para elegir o **Esc** para cerrarla. **Espacio** marca o desmarca la casilla que tiene el foco.
- **General → Privacidad y consultas** controla el correo enmascarado, la consulta de actividad de la cuenta y la [actividad local por agente](#actividad-local-por-agente). La actividad de cuenta y la local empiezan desactivadas y son independientes. El [historial de actividad local](#historial-de-actividad-local) requiere activar la monitorización local y dar permiso para guardar resúmenes.
- **Avanzada** agrupa 13 opciones de visualización. **Esencial**, el perfil de una instalación nueva, incluye las ventanas de cinco horas y semana que existan, las horas de actualización y los reinicios automáticos. **Ampliado** añade el plan confirmado, otras ventanas, la reserva GPT, créditos, reinicios adicionales, motivos de restricción y el acceso a Estadísticas.
- Al cambiar cualquier elemento de presentación se activa **Personalizado**. El modo elegido no altera el correo, los avisos, las consultas, el inicio ni las actualizaciones. Los errores y restricciones importantes se indican siempre. Las franjas del icono y el histórico de capacidad siguen funcionando aunque ocultes una fila.
- **Vista previa** resume el menú y el panel con la última lectura disponible. La hora del menú y la del panel se eligen por separado. Los reinicios adicionales pueden aparecer en el menú, en Detalles o en ambos. El desplazamiento vertical permite recorrer las vistas extensas.
- **Panel visual al pasar el ratón por el icono** muestra una barra por ventana disponible y la hora de la lectura. Si prefieres texto, desmárcalo y pulsa **Guardar**. El alto contraste usa el texto de Windows.
- **Iniciar con Windows** usa un único acceso directo para tu usuario, con Windows Script Host. Si se reconoce otra instalación, marca **Actualizar el acceso de inicio con Windows**, pulsa **Guardar** y revisa las rutas antes de confirmar. Si cancelas, se conserva el acceso anterior. No se sustituye ningún enlace desconocido.
- **Avisos** permite elegir cuándo recibir mensajes sin cambiar los colores del icono. En **5 horas** puedes activar por separado el ámbar (50 %) y el rojo (20 %). Por defecto, solo está activo el rojo. En **Avisos semanales según el icono**, cada fila tiene sus propias casillas. Con **Un cuadrado**, ambos avisos vienen activados y se respetan los ajustes semanales anteriores. Con **Dos franjas**, ambos vienen desactivados.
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

## Actividad local por agente

Es opcional. Si solo necesitas conocer la cuota restante, déjala desactivada. El monitor seguirá funcionando como antes, sin cargar el receptor ni editar la configuración de Codex.

1. En **Configuración → General → Privacidad y consultas**, marca **Monitorizar la actividad local de Codex**. Pulsa **Guardar** y revisa el aviso. Cancelar la confirmación deja los cambios sin aplicar.
2. Al aceptar se añade un bloque al `config.toml` existente en `CODEX_HOME` o, por defecto, en `%USERPROFILE%\.codex`. Incluye un servidor MCP compartido en `127.0.0.1`, un puerto local y una clave de enlace aleatorios y dos [hooks de Codex](https://learn.chatgpt.com/docs/hooks). Protege ese archivo. La integración afecta a los clientes que lo utilicen.
3. Reinicia Codex y abre `/hooks` en la CLI. En cada equipo, Codex puede pedirte que revises dos hooks, **PreModelRequest** y **PostModelRequest**. Antes de elegir **Trust**, comprueba el origen de cada uno y que ambos llaman solo a `codex_monitor_local/cm_record`. Si hay diferencias, cancela y revisa la configuración. El monitor no otorga permisos. Codex omite los hooks pendientes de confianza. Necesitas una versión que admita esos eventos, las plantillas por hilo y MCP por HTTP.
4. Abre **Actividad local** en la bandeja. Los números de sesión y subagente son locales y temporales. Cada fila muestra el último modelo, el estado de la petición, la duración aproximada del último intento terminado, los tokens observados y los recuentos de errores y cancelaciones. El panel se actualiza cada segundo mientras está abierto.

![Actividad local con el agente principal y un subagente en una misma sesión](assets/screenshots/codex-monitor-actividad-local.png)

**¿Desde cuándo se cuenta?** La cabecera muestra la fecha y la hora de la primera petición observada y el tiempo transcurrido desde entonces, incluidas las pausas. Cerrar el panel u ocultar los créditos conserva el recuento. Si pulsas **Borrar tabla**, reinicias el monitor o desactivas y vuelves a activar la función, el reloj empezará con el siguiente evento nuevo. Un cierre que llegue después del borrado cuenta en el nuevo periodo sin duración si ya no está su inicio.

En el ejemplo ficticio llegaron tres cierres y queda un inicio pendiente. Solo dos cierres tienen tokens. El agente principal suma 254.300 tokens conocidos, de los que 240.000 se reutilizaron desde la caché. El asterisco avisa de que falta el consumo de otra petición que terminó con error. Los 6.040 tokens del subagente se cuentan en su propia fila.

**Cómo leer los tokens.** Cada agente acumula lo que Codex lee (**Sin caché** y **En caché**) y lo que genera (**Salida**). Las tres columnas suman el **Total de tokens**. El contexto puede volver a contar en cada petición. La parte sin caché también puede incluir contexto anterior. Si falta el desglose de algún total, verás guiones en las tres columnas y se conservará el total comunicado.

**Créditos estimados.** En **Actividad local**, marca **Mostrar consumo estimado en créditos**. La opción empieza desactivada y se recuerda al cerrar. Pulsa el icono de información para consultar el cálculo. Puedes ocultar la columna sin borrar los datos.

El monitor aplica las [tarifas estándar publicadas por OpenAI](https://help.openai.com/en/articles/12642688-chatgpt-rate-card-for-plus-pro-and-business) a cada petición y suma los resultados por agente y subagente. Con GPT-6.3 Astra, multiplica los tokens sin caché por 200, los de caché por 10 y los de salida por 1.000. Suma los tres productos y divide entre un millón. Si cambia el modelo, cada petición conserva su tarifa. En la primera fila del ejemplo, la entrada sin caché aporta 2,50 créditos, la caché 2,40 y la salida 1,80. En total, 6,70 créditos estimados. Solo se redondea al mostrar el resultado. Un guion indica que falta el desglose o una tarifa conocida.

La estimación sirve para comparar agentes. Tu suscripción puede cubrir parte o todo ese consumo. **No equivale a la cuota real de Codex ni a los créditos cobrados.** Usa las tarifas estándar revisadas el 29 de diciembre de 2026, sin ajustes por velocidad, plan ni promociones. La [ventana de contexto](https://learn.chatgpt.com/docs/glossary) muestra cuánta información puede manejar el modelo a la vez. Si Codex resume la conversación, el espacio ocupado puede bajar y los contadores acumulados se mantienen.

**Cobertura de peticiones observadas.** La cabecera resume la tabla. Selecciona una fila para consultar sus cifras. Los eventos que nunca llegaron no se pueden contar. Los clientes que comparten la configuración pueden corresponder a distintas cuentas, planes o espacios. La identidad de la lectura de cuota no identifica al autor de esas peticiones. La tabla y el historial local no se suman a Estadísticas.

| Indicador | Qué cuenta |
| --- | --- |
| Cierres | Intentos terminados observados, incluidos errores, cancelaciones y reintentos distintos. Un turno puede contener muchos intentos. |
| Con total | Cierres cuyo total de tokens es un entero no negativo que se puede acumular. Un cero comunicado sí cuenta. |
| Desglose | Totales coherentes con entrada, caché y salida. La caché forma parte de la entrada y el razonamiento de la salida. |
| Tarifa | Cierres con tarifa de modelo conocida, aunque no haya tokens. |
| Estimables | Cierres que tienen tanto desglose válido como tarifa. Si algún total carece de uno de ellos, los créditos acumulados se muestran con un guion. |
| Pendientes | Inicios en memoria sin cierre conocido. A partir de cinco minutos sin un inicio pendiente reciente, el estado pasa a **Sin confirmar**. Un cierre posterior puede completar el recuento. |

Un **asterisco** identifica una suma parcial por cierres sin total. Si no hay ningún total válido se muestra un guion. La columna de modelo indica el último observado, aunque el agente haya usado varios. La duración corresponde al último cierre si se recibió su inicio. Terminar una petición o pasar un tiempo sin actividad no implica que hayan acabado el turno, el agente o la sesión Persistent.

**Límites de memoria.** Se conservan por separado hasta 64 inicios pendientes por agente y los últimos 8.192 cierres del receptor. Los duplicados recientes se descartan incluso al borrar la tabla o retirar una sesión. Un cierre muy antiguo o repetido tras reiniciar el receptor puede volver a contar. Al retirar inicios o sesiones se avisa de que faltan filas o pendientes. Se da prioridad a conservar sesiones con peticiones abiertas.

**Coste y privacidad.** El receptor vive en el monitor, sin procesos adicionales por agente. Consume memoria y los hooks síncronos pueden añadir latencia. Solo recibe los campos seleccionados para identificar peticiones, modelo, estado y consumo. No solicita mensajes, respuestas ni texto de errores. Mantiene hasta 128 agentes en memoria y retira sesiones antiguas al alcanzar el límite. **Borrar tabla**, desactivar la opción o salir descarta los contadores en directo. Si activas el historial, los resúmenes se conservan aparte. No se recuperan eventos que el monitor no haya recibido.

**Para desactivarlo**, desmarca la opción, guarda, confirma y reinicia los clientes de Codex. Se retira el bloque reconocido y se conservan los ajustes de confianza que haya escrito Codex. Si el bloque cambió, el receptor se detiene y el monitor avisa para que revises manualmente las líneas entre `# >>> Codex Monitor MCP v1` y la línea que termina en `# <<< Codex Monitor MCP v1`, ambas incluidas. Si falta el bloque o el puerto está ocupado al iniciar, el menú indica que el receptor está detenido.

Salir del monitor conserva la opción y el bloque para el próximo inicio. Mientras esté cerrado puedes perder eventos o ver avisos de conexión en Codex. Otro proceso local podría ocupar el puerto. **Abre primero el monitor y reinicia los clientes de Codex si dejan de llegar peticiones.** Los [hooks MCP](https://learn.chatgpt.com/docs/hooks) solo usan conexiones existentes. La comprobación del bloque con el panel abierto no confirma que haya conexión o confianza. Las sesiones con orquestación en la nube pueden no usar los hooks locales. Desactiva la opción antes de cambiar de `CODEX_HOME`, volver a una versión anterior o desinstalar.

### Historial de actividad local

Para comparar varios días, activa **Configuración → General → Privacidad y consultas → Guardar el historial de actividad local** y pulsa **Guardar**. La casilla solo está disponible si monitorizas la actividad local. Viene desmarcada. Se empieza a guardar con la siguiente petición, sin copiar la tabla anterior ni cambiar la configuración de Codex.

1. Abre **Historial de actividad…** desde la bandeja y elige una fecha. **Ver histórico** sigue mostrando los límites y saldos de la cuenta por separado.
2. La primera fila resume el día. Debajo se desglosa por periodo, sesión, agente y modelo. Al reiniciar el monitor, borrar la tabla o reactivar el guardado empieza otro periodo. Los números de sesión y subagente son locales y pueden repetirse en periodos distintos.
3. **Desde** y **Hasta** indican el primer y el último evento observados. El **Intervalo** incluye las pausas. Los intervalos de agentes que trabajan a la vez se solapan. Los tokens se asignan al día local en el que llega el resultado de la petición. Pulsa **Actualizar** para incluir los últimos datos.
4. Los créditos se estiman con las tarifas de cada modelo antes de redondear. Pueden estar cubiertos por la suscripción. Un guion indica que falta información. Los modelos sin tarifa reconocida se agrupan como **Otro**.

![Resumen diario de actividad local con datos ficticios](assets/screenshots/codex-monitor-historial-local.png)

**Cobertura del día.** Se cuentan los cierres recibidos mientras el guardado estaba activo. Un inicio solo contribuye al intervalo. Si cambia el día o el guardado, el cierre se asigna al día y periodo de recepción. No se deducen pendientes históricos. Un interrogante señala datos anteriores sin recuento de cierres. En días mixtos puedes seleccionar cada fila nueva para ver su cobertura. Un bloque ilegible se omite con aviso.

**Privacidad y conservación.** El monitor guarda resúmenes en archivos JSON en `%LOCALAPPDATA%\CodexMonitor\logs\actividad-local`. Incluyen versión de formato, horas, números locales, modelo, tokens, créditos estimados, recuentos de cobertura, errores y cancelaciones. Se guardan aunque ocultes la columna de créditos en directo. No se escriben mensajes, respuestas, instrucciones, texto de errores, correos, claves ni identificadores originales de Codex. Las cuentas que comparten el monitor también comparten este historial.

El guardado se realiza en segundo plano unos 10 segundos después de recibir actividad y al cerrar normalmente. Un cierre inesperado puede perder los últimos cambios. Si hay un error de escritura, el monitor vuelve a intentarlo y avisa de que el historial puede estar incompleto. Para limitar el uso de memoria, admite hasta 1.024 combinaciones de sesión, agente y modelo por periodo diario y hasta ocho periodos pendientes de escritura. Si se alcanza un límite, pueden faltar datos.

- **Borrar tabla** reinicia los contadores en directo y conserva el historial.
- **Desmarcar el historial y guardar** detiene el registro. Lo ya guardado sigue disponible hasta que lo borres.
- **Borrar historial…** pide confirmación y elimina todos los días guardados. Conserva la tabla en directo y el histórico de cuota. Si dejas el guardado activo, volverás a tener datos con la siguiente petición.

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
- **Icono**. Si la lectura completa solo incluye el límite semanal, un cuadrado muestra su color. Con dos franjas, la superior corresponde a cinco horas y la inferior a una semana. El gris indica que esa ventana falta, que su reinicio está pendiente de confirmación, que hay un error o restricción, o que la lectura ha caducado. Las demás duraciones y la reserva GPT son opcionales.
- **Al pasar el ratón** se abre un panel compacto con las ventanas disponibles, sus porcentajes restantes y la hora local. Se cierra al retirar el puntero, renovar la lectura o abrir el menú. El icono solicita a Windows una sola ayuda emergente mediante el protocolo 4. Si el protocolo o el panel no están disponibles se usa el texto nativo. Ante errores, restricciones o datos caducados también se informa del estado en texto.
- **Barras**. Indican capacidad restante. Verde por encima del 50 %, ámbar por encima del 20 % y hasta el 50 %, rojo hasta el 20 % incluido. La fecha es local y el tiempo restante aproximado se recalcula al abrir el menú o actualizar. Una fecha vencida necesita una nueva lectura.
- **[Avisos](#avisos-de-capacidad-en-windows)**. Al entrar en el color correspondiente, la notificación muestra «Capacidad de 5 horas» o «Capacidad semanal» y el porcentaje restante. El indicador conserva la escala verde, ámbar y roja. En ámbar, la «C» es ámbar y la aguja apunta al centro. En rojo, la «C» es roja y la aguja apunta a la derecha. Si coinciden ambos avisos, se agrupan bajo «Capacidad restante» y el rojo tiene prioridad. El monitor solicita a Windows la cabecera «Codex Monitor». Si Windows rechaza el espacio, prueba con «CodexMonitor».
- **Frecuencia de los avisos**. La primera lectura, un cambio de cuenta detectado o un cambio de ventana establecen una nueva referencia. **Pausar avisos durante 1 h** silencia estos avisos hasta que transcurra la hora, los reanudes o cierres el programa. Las consultas y el histórico continúan.
- **Reinicio automático**. Bajo cada barra verás la fecha y hora locales y el tiempo aproximado restante cuando se conocen. La renovación de una ventana es independiente de los reinicios adicionales.
- **Créditos y reinicios adicionales**. El saldo y el recuento se muestran cuando Codex los facilita. Si falta el recuento se omite la sección. Un cero explícito indica que no quedan reinicios. Se indica si faltan fechas o si el primer vencimiento conocido procede de detalles parciales. Si vence una fecha, los datos caducan o hay una restricción, se pide confirmar la disponibilidad sin restar unidades por el reloj. Nunca se compran ni aplican reinicios.
- **Restricciones**. El motivo se muestra si está activada la explicación y Codex señala un límite de uso o gasto, créditos agotados o un límite individual o de la organización. Si el motivo falta, se desconoce o hay señales contradictorias, se indica la incertidumbre. Desactivar la explicación mantiene el aviso esencial. No se promete una hora de desbloqueo.
- **Sesión sin confirmar**. Un cambio de cuenta entre las respuestas o una sesión cerrada descarta los datos de pantalla de la lectura anterior. Ante un fallo de lectura también se retiran los datos de la sesión anterior. Se conserva el histórico.
- **Ver histórico**. Abre un resumen local en texto. Se anotan la primera referencia y los cambios de porcentaje o de fecha de reinicio de las ventanas de cinco horas y semanal. Un aumento no permite distinguir un reinicio ordinario, extraordinario o un ajuste. Los cambios exclusivos de créditos no generan entradas.

### Avisos de capacidad en Windows

Estas capturas muestran notificaciones reales de Windows con datos simulados. El porcentaje indica la capacidad que queda en cada periodo. Puedes elegir qué avisos recibir en **Configuración → General**.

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

Se ha observado el uso con cuentas Plus y Business. Otras etiquetas se han comprobado con respuestas de prueba. Según la cuenta, pueden aparecer cinco horas y semana, solo una ventana u otras duraciones. Se muestran las ventanas comunicadas por Codex. Cuando hay asignación compartida, ChatGPT y Codex pueden consumir la misma cuota.

El modelo y la tarea influyen en el consumo. El monitor no reparte el gasto por aplicación o modelo ni convierte porcentajes en mensajes, horas de trabajo o coste. El porcentaje tampoco garantiza que una operación esté permitida. Ante dudas, consulta **Ajustes → Uso** y los avisos de tu espacio.

Consulta la documentación de OpenAI sobre [uso compartido](https://help.openai.com/en/articles/20001625-understanding-chatgpt-and-codex-shared-usage-limits), [planes](https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan) y [reinicios](https://help.openai.com/en/articles/20001498-how-resets-work-in-codex).

## Privacidad

Cada búsqueda de versiones realiza una petición HTTPS a la API pública de GitHub, sin autenticación, cookies, redirecciones ni identificadores de instalación. Se utiliza un nombre de aplicación genérico. GitHub recibe los datos técnicos habituales de una conexión HTTPS, incluida la dirección IP de origen. Codex Monitor no añade correos, identificadores de cuenta, rutas, nombres de equipo ni datos de consumo a la petición. No incluye telemetría ni analítica. Abrir la publicación es una acción independiente que utiliza tu navegador.

El archivo local `%LOCALAPPDATA%\CodexMonitor\updates.json` guarda la hora de consulta, la espera de la API, el resultado, la última etiqueta conocida y su fecha, la etiqueta disponible y las versiones ya avisadas. Eliminarlo reinicia la espera y el registro de avisos. El monitor no guarda la respuesta completa de GitHub.

El monitor se comunica por entrada y salida estándar con un [servidor local de Codex](https://developers.openai.com/codex/app-server/). Codex usa su sesión y puede contactar con OpenAI. El monitor solicita los límites con la frecuencia configurada y consulta la identidad cuando existe una referencia de cuenta. El plan, los reinicios y las restricciones aprovechan esas mismas lecturas. El plan y los motivos de restricción no se guardan en disco. No abre directamente archivos de credenciales. Solicita una ubicación SQLite temporal al auxiliar y comprueba la presencia de archivos antes de consultar la cuenta. Esto no aísla todo el entorno de Codex.

El histórico queda en `%LOCALAPPDATA%\CodexMonitor\logs\usage-history.jsonl`. Incluye horas, porcentajes y, cuando existen, saldos y reinicios. Es común a las cuentas de ese usuario de Windows. No guarda el correo ni identificadores. Se conserva hasta que lo borres. La vista regenerable está en `%TEMP%\CodexMonitor\usage-history-view.txt`. Evita compartir estos archivos o capturas de la sesión real.

## Si algo falla

### Primer arranque en otro equipo

1. **Comprueba qué copia está abierta.** Sincronizar la carpeta o extraer un ZIP no sustituye el programa en ejecución. Si ya hay un monitor en la bandeja, elige **Salir** antes de abrir `portable\iniciar-monitor.vbs` desde la carpeta nueva. Al salir se reinicia la tabla en directo y se conserva el historial guardado.
2. **Comprueba la cuota primero.** En una instalación nueva, deja desmarcada **Monitorizar la actividad local de Codex**. Si ya la usabas, puedes mantener tus ajustes. Abre Codex, comprueba la sesión y pulsa **Actualizar ahora** en el monitor. El inicio del auxiliar puede tardar hasta 45 segundos. Si tu cuenta solo tiene límite semanal, ver un único cuadrado con el porcentaje semanal es normal.
3. **Si Codex pide «Trust», identifica qué está solicitando.** El monitor consulta los porcentajes mediante [`account/rateLimits/read`](https://learn.chatgpt.com/docs/app-server). La actividad por agente usa dos [hooks](https://learn.chatgpt.com/docs/hooks) de un mismo servidor local. Si solo quieres ver la cuota, no necesitas aprobar esos hooks. Si quieres ver la actividad, revisa [cómo verificar ambos antes de conceder confianza](#actividad-local-por-agente).
4. **Si aún falla, anota el mensaje exacto** del icono y si apareció antes o después de activar la actividad local. Indica si faltan los porcentajes, la tabla por agente o ambos. Evita compartir `config.toml`, archivos de sesión o capturas con datos de cuenta.

### Mensajes y soluciones

| Síntoma | Qué hacer |
| --- | --- |
| No aparece el icono | Comprueba los iconos ocultos. Desde PowerShell, en la carpeta extraída, ejecuta `pwsh -NoProfile -File .\portable\codex-monitor.ps1` para ver errores de inicio. |
| Codex no detectado o SQLite sin verificar | Abre y actualiza la aplicación de escritorio. Comprueba la instalación local indicada arriba. El monitor detiene la consulta si no puede verificar el directorio temporal. |
| Error, lectura parcial o sin límites | Comprueba la conexión y la sesión. Usa **Actualizar ahora**. Tras cinco minutos sin lectura válida se indican datos desactualizados. Con el intervalo de cinco minutos se admite un minuto adicional para recibir la siguiente respuesta. Nunca interpretes un hueco como consumo cero. |
| Fallo al iniciar el auxiliar o cierre inesperado | Abre Codex y comprueba si avisa de un error en la configuración. Si acabas de activar la actividad local, desactívala desde el monitor, reinicia Codex y vuelve a comprobar la cuota. |
| Abre Codex y revisa la sesión | Comprueba que has iniciado sesión en Codex en este equipo. Vuelve al monitor y pulsa **Actualizar ahora**. |
| Tiempo de espera agotado al consultar Codex | Espera a que Codex termine de abrirse, comprueba la conexión y vuelve a intentarlo. Si se repite, anota si ocurre solo al arrancar. |
| Uso restringido | Comprueba el aviso oficial de la cuenta o del espacio, incluso si queda porcentaje. |
| Acceso no reconocido o duplicado | Revisa la carpeta Inicio de tu usuario. Si conservas la copia anterior, desactiva su inicio desde esa copia. El monitor no elimina accesos ajenos. |
| Actividad local está vacía | Abre primero el monitor y revisa la confianza de los dos hooks con `/hooks` en la CLI. Si usas ChatGPT Desktop, ciérralo por completo, también en segundo plano, y vuelve a abrirlo. Envía un mensaje nuevo. La tabla se actualiza sola. **Actualizar ahora** consulta los límites y no recupera peticiones anteriores. |
| El total supera la ventana de contexto | El total acumula todas las peticiones observadas. La ventana indica el espacio ocupado en ese momento. Un mismo texto puede contar varias veces en la tabla. |
| Falta el histórico | Espera una lectura identificada de cinco horas o semanal y comprueba el espacio libre. |
| No llegan avisos | Verifica la pausa y los permisos de notificación de Windows. |
| Comprobación no disponible | Comprueba la conexión directa a GitHub y los permisos de escritura del directorio de ajustes. La consulta tiene un límite de diez segundos y no usa un proxy. Si GitHub limita las solicitudes, espera antes de volver a intentarlo. |

Para compartir un diagnóstico, ejecuta `pwsh -NoProfile -File .\tools\codex-monitor-diagnostic-share.ps1`. Devuelve indicadores técnicos booleanos. El diagnóstico completo `tools\codex-monitor-diagnostic.ps1` puede mostrar rutas, consumo, plan y créditos. Guárdalo en privado. Ambos prueban también la consulta de actividad de Codex.

## Actualización y desinstalación

### Desde 1.3.0 RC1 o RC2

Las dos candidatas muestran el mismo número que la versión estable. La búsqueda de actualizaciones no detectará el cambio.

1. Verifica la suma de `Codex-Monitor-1.3.0.zip` y extrae el contenido en una carpeta nueva. Elige **Salir** en la bandeja del monitor anterior y abre `portable\iniciar-monitor.vbs` desde la carpeta nueva.
2. Comprueba la primera lectura en **Detalles**. Si usas el inicio con Windows, revisa el acceso en **Configuración** y confirma su actualización cuando reconozcas las dos rutas.
3. Si tenías activada la actividad local, comprueba que la siguiente petición aparezca en la tabla. Si no llega, consulta la [ayuda de primer arranque](#primer-arranque-en-otro-equipo). La tabla en directo empieza un periodo nuevo. Se conservan las preferencias y los resúmenes guardados. Los periodos anteriores sin datos de cobertura se identifican con «?».

### Desde 1.2.x

1. Elige **Salir** en la bandeja y conserva la copia anterior. Verifica y extrae el ZIP como se indica en **Inicio rápido**. Ejecuta `portable\iniciar-monitor.vbs` en la carpeta nueva.
2. Comprueba la primera lectura. Si cambiaste de carpeta y usas el inicio con Windows, revisa el destino del acceso en **Configuración** y confirma su actualización.
3. La actividad local empieza desactivada. Si la pruebas y quieres volver a 1.2.x, desactívala desde la 1.3.0, guarda, confirma y reinicia Codex antes de abrir la copia anterior.

### Desde 1.1.0 o 1.0.0

El esquema 3 conserva las opciones de 1.1.0 y utiliza Personalizado si la selección no coincide con los perfiles. Al migrar desde 1.1.0 deja la nueva consulta de actividad desactivada. No se reescribe el archivo al abrir la aplicación. Tras guardar en 1.2.0, la versión anterior tratará estos ajustes como un esquema posterior. Conserva una copia de las preferencias si necesitas volver a 1.1.0.

1. Selecciona **Salir** en el menú de la bandeja. Conserva la carpeta anterior hasta comprobar el inicio de la nueva versión.
2. Verifica y extrae el ZIP completo como se indica en **Inicio rápido**. Ejecuta `portable\iniciar-monitor.vbs` de la carpeta nueva y comprueba la primera lectura. El histórico anterior se conserva en tu perfil de Windows, sin copiarlo ni convertirlo.
3. Si usabas el inicio automático, entra en **Configuración**. Cuando se reconozca el acceso anterior, selecciona **Actualizar el acceso de inicio con Windows**, guarda y confirma las rutas. Ante un acceso no identificado o duplicado, revisa la carpeta Inicio. El monitor lo conserva sin cambios.
4. Comprueba los avisos y la información visible. La búsqueda de nuevas versiones se activa solo si la eliges. Puedes conservar la versión anterior como respaldo hasta verificar el funcionamiento de la nueva.

### Desinstalación

Si quieres eliminar el historial de actividad, desactiva su guardado y usa **Historial de actividad… → Borrar historial…**. Desmarca **Monitorizar la actividad local de Codex** e **Iniciar con Windows**, guarda y selecciona **Salir**. Si usabas la actividad local, reinicia Codex. Elimina la carpeta extraída. Si quieres borrar también los datos, elimina el histórico, las preferencias, el estado de actualizaciones y la vista temporal indicados arriba. Estos archivos son comunes a las copias del monitor de tu usuario de Windows.

## Publicar una versión futura

1. En el repositorio público, prepara y valida la versión con el mismo número en `portable/updates.ps1`, la identificación del cliente en `portable/runtime.ps1`, README y CHANGELOG. Mantén separados el código público y el material de revisión interno.
2. Prueba el ZIP extraído, calcula su SHA-256 y comprueba que solo contiene los archivos de distribución. No incluyas el ZIP de evidencias.
3. Con autorización para publicar, crea un borrador en [GitHub Releases](https://github.com/fran2k2-GH/codex-monitor/releases) sobre el commit público aprobado. Usa una etiqueta de tres componentes numéricos, por ejemplo `v1.2.0` o `1.2.0`. Adjunta el ZIP, su suma y las notas de versión.
4. Para una versión estable, desmarca la opción de versión preliminar, selecciona **Set as latest release** y publica. Los borradores, las versiones preliminares y las etiquetas con sufijos no generan avisos. Una etiqueta de Git por sí sola no crea una publicación.
5. Comprueba en la [API de publicaciones](https://docs.github.com/en/rest/releases/releases#get-the-latest-release) la etiqueta y los indicadores de borrador y versión preliminar. Desde una versión anterior con esta función, pulsa **Buscar actualizaciones ahora** y verifica el enlace y la ausencia de avisos repetidos. Consulta la [guía de GitHub](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository).

Consulta los [cambios de versión](CHANGELOG.md) y la [licencia MIT](LICENSE).
