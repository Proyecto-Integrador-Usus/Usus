INSERT INTO categoria (slug, nombre, descripcion)
VALUES ('other', 'Otros', 'Artículos generales que no encajan en otras categorías')
ON CONFLICT (slug) DO NOTHING;
