-- Un punto de recolección solo se comparte por decisión del propietario.
ALTER TABLE articulo ADD COLUMN IF NOT EXISTS punto_recoleccion text NOT NULL DEFAULT '';
