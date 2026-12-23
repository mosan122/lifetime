/// Identificación propia ante los servicios públicos de OpenStreetMap.
///
/// Nominatim y tile.openstreetmap.org exigen un User-Agent que nombre la app.
/// El valor por defecto de las librerías HTTP no vale.
const kLifeTimeOsmUserAgent =
    'LifeTime/1.0 (com.mosansoft.lifetime; contact: support@lifetime.app)';
