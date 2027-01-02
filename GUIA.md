# Codex Monitor 1.5.0 · Guía rápida para Windows

**Primer uso.** Necesitas Windows, PowerShell 7 en PATH y Codex instalado con una sesión iniciada. Tras verificar y extraer el ZIP, abre `portable\iniciar-monitor.vbs` y haz clic derecho en el icono. Si ya usas el Monitor, lee primero [cómo cambiar de versión](README.md#actualización-y-regreso-a-130).

**Para empezar**, abre Estado de la cuota. Un 43 % semanal indica lo que queda. Los créditos adicionales son un saldo separado. Si quieres comparar tareas, activa la [actividad local](README.md#actividad-local-por-agente) y marca el inicio antes de enviar la petición. El importe estimado no demuestra un cobro. Si faltan datos, abre Diagnóstico del Monitor.

## Antes de un fallo

1. Compara `Get-FileHash .\Codex-Monitor-1.5.0.zip -Algorithm SHA256` con `Codex-Monitor-1.5.0-SHA256.txt`. Si coinciden, extrae el ZIP completo en una carpeta nueva de confianza. Conserva la instalación anterior si la tienes.
2. Abre **`portable\Recuperar.bat`**. Funciona con Codex y el Monitor cerrados. En la nueva versión también puedes elegir **Copias manuales y recuperación…** en la bandeja. El lanzador requiere PowerShell 7 en Archivos de programa y Python oficial 3.13 o posterior registrado para todos los usuarios. El Monitor funciona sin Python.
3. Con la configuración en buen estado y sin ediciones en curso, elige **1** para `config.toml`, comprueba el origen y escribe **GUARDAR**. Espera la confirmación. Abre de nuevo la utilidad y repite con **2** para `settings.json`. Si falta alguno, comprueba el perfil y la ruta. **3** permite verificar las copias y salir con Intro.
4. Repite el guardado tras cada cambio que quieras conservar. No hay programación ni borrado automático. Una copia idéntica a la última se reutiliza. El límite es de 2 MiB por archivo. Una comprobación correcta no garantiza que estén todos los ajustes.

## Si Codex o el Monitor no arrancan

Abre **`portable\Recuperar.bat`**, elige **3** y selecciona la copia por archivo y fecha. Escribe **RECUPERAR**. Repite para el otro archivo si procede. La herramienta verifica la copia y muestra la ruta de una carpeta privada nueva bajo `%LOCALAPPDATA%\CodexMonitor-Copias`. El original queda intacto, aunque falte o esté dañado.

**El archivo recuperado queda en claro y puede contener secretos.** No lo compartas. Si se interrumpió la extracción, no uses el archivo incompleto. Revisa permisos, hooks y configuración antes de decidir si lo aplicas manualmente. La utilidad no concede confianza. Las copias cifradas dependen de la cuenta y el equipo Windows. No cubren la pérdida del perfil o del disco, los históricos ni las sesiones.

## Cambiar de versión y volver

- Conserva un respaldo privado y verificado de los datos vigentes, incluidos ambos históricos. Espera a que no queden peticiones ni escrituras pendientes. Usa **Salir** y confirma el cierre completo. Mantén una sola instancia.
- Con PowerShell 7 en PATH y Codex configurado, abre `portable\iniciar-monitor.vbs` o `iniciar-monitor.bat`. Comprueba **1.5.0** en la bandeja y en **Configuración**. Usa **Actualizar cuota ahora** y **Diagnóstico del Monitor**. Si usas actividad local, verifica una petición nueva y su guardado. La consulta automática de versiones es opcional.
- Para volver, repite la espera y el cierre. Conserva los datos actuales y abre la instalación original de **1.3.0**. Las dos versiones comparten históricos. Evita sobrescribirlos con copias antiguas. Si el cierre o el guardado son dudosos, detente antes de abrir otra instancia.

[Guía completa](README.md) · [Cambios](CHANGELOG.md) · [Licencia](LICENSE)
