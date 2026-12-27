/// Identificación propia ante los servicios públicos de OpenStreetMap.
///
/// Nominatim y tile.openstreetmap.org exigen un User-Agent que nombre la app.
/// El valor por defecto de las librerías HTTP no vale.
const kLifeTimeOsmUserAgent =
    'LifeTime/1.0 (com.mosansoft.lifetime; contact: support@lifetime.app)';

/// Cabeceras mutables para [NetworkTileProvider].
///
/// flutter_map escribe `User-Agent` en este mapa; uno `const` lanza
/// `Cannot modify unmodifiable map`.
Map<String, String> lifetimeOsmTileHeaders() => {
      'User-Agent': kLifeTimeOsmUserAgent,
    };
