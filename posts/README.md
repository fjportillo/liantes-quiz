# Posts para redes (imágenes 1080×1350)

- `plantilla-reto-diario.html`: clasificación provisional del reto + promo del campeonato. Edita el bloque `const R=[[nombre,puntos,aciertos,cuadro],…]` (top 8), el número del reto (`#NN`), la fecha, la hora y los jugadores. Datos: tabla `retos` de Supabase (Liantes) del día. Nº de reto = días desde el 19-11-2026 (#1) + 1.
- `plantilla-nuevas-reglas.html`, `normas.html`: imágenes de las reglas.
- `captura.js`: genera el PNG (`node captura.js plantilla-reto-diario.html reto.png`).
- `logo.png`: logo usado por las plantillas.
