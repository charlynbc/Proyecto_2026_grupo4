package uy.edu.proyecto.backend.anuncio;

import java.time.OffsetDateTime;
import java.util.List;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class CarteleraRepository {
    private final JdbcTemplate jdbc;
    public CarteleraRepository(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    void bloquearCambios() { jdbc.queryForObject("SELECT pg_advisory_xact_lock(20261114, 1) IS NULL", Boolean.class); }
    List<AnuncioDTO.Posicion> posiciones() {
        return jdbc.query("SELECT posicion_carrusel,id_anuncio FROM public.anuncio WHERE posicion_carrusel IS NOT NULL ORDER BY posicion_carrusel",
                (rs, n) -> new AnuncioDTO.Posicion(rs.getInt(1), rs.getLong(2)));
    }
    boolean existe(long id) { return Boolean.TRUE.equals(jdbc.queryForObject(
            "SELECT EXISTS(SELECT 1 FROM public.anuncio WHERE id_anuncio=?)", Boolean.class, id)); }
    void reemplazar(List<AnuncioDTO.Posicion> posiciones) {
        jdbc.update("UPDATE public.anuncio SET posicion_carrusel=NULL WHERE posicion_carrusel IS NOT NULL");
        for (var p : posiciones) jdbc.update("UPDATE public.anuncio SET posicion_carrusel=? WHERE id_anuncio=?", p.posicion(), p.anuncioId());
    }
    private static final String ADMINISTRACION = """
            SELECT a.id_anuncio,a.titulo,a.publicado_en,a.vigente_desde,a.vigente_hasta,a.posicion_carrusel,
              CASE WHEN a.vigente_desde > CURRENT_TIMESTAMP THEN 'PROGRAMADO'
                   WHEN a.vigente_hasta <= CURRENT_TIMESTAMP THEN 'VENCIDO' ELSE 'VIGENTE' END estado,
              p.id_imagen portada_id,p.referencia_archivo portada_referencia
            FROM public.anuncio a
            LEFT JOIN LATERAL (
              SELECT i.id_imagen,i.referencia_archivo FROM public.imagen_anuncio i
              WHERE i.id_anuncio=a.id_anuncio ORDER BY i.orden,i.id_imagen LIMIT 1) p ON true
            """;
    /** La primera imagen de una novedad (la portada), con su referencia de archivo sin firmar. */
    record Portada(long id, String referencia) { }
    /** Una fila de la lista de gestion y la referencia de su portada, o null si no tiene imagenes. */
    record Fila(AnuncioDTO.Administracion fila, Portada portada) { }
    private static Fila fila(java.sql.ResultSet rs, int n) throws java.sql.SQLException {
        var administracion = new AnuncioDTO.Administracion(rs.getLong(1),rs.getString(2),
                rs.getObject(3,OffsetDateTime.class),rs.getObject(4,OffsetDateTime.class),
                rs.getObject(5,OffsetDateTime.class),rs.getString("estado"),rs.getObject(6, Integer.class));
        var portadaId = rs.getObject("portada_id", Long.class);
        return new Fila(administracion, portadaId == null ? null
                : new Portada(portadaId, rs.getString("portada_referencia")));
    }
    List<Fila> listar() {
        return jdbc.query(ADMINISTRACION + "ORDER BY a.publicado_en DESC,a.id_anuncio DESC", CarteleraRepository::fila);
    }
    /** Una fila de administracion (con estado y posicion, sin portada), o null si no existe. */
    AnuncioDTO.Administracion administracion(long id) {
        return jdbc.query(ADMINISTRACION + "WHERE a.id_anuncio=?", CarteleraRepository::fila, id)
                .stream().findFirst().map(Fila::fila).orElse(null);
    }
    void actualizarTexto(long id, String titulo, String resumen, String texto) {
        jdbc.update("UPDATE public.anuncio SET titulo=?, resumen=?, texto=? WHERE id_anuncio=?",titulo,resumen,texto,id);
    }
    record ImagenPropia(long id, String referencia) { }
    List<ImagenPropia> imagenes(long anuncioId) {
        return jdbc.query("SELECT id_imagen,referencia_archivo FROM public.imagen_anuncio WHERE id_anuncio=? ORDER BY orden,id_imagen",
                (rs,n) -> new ImagenPropia(rs.getLong(1),rs.getString(2)),anuncioId);
    }
    void agregarImagen(long anuncioId, String referencia, int orden) {
        jdbc.update("INSERT INTO public.imagen_anuncio(id_anuncio,referencia_archivo,orden) VALUES (?,?,?)",anuncioId,referencia,orden);
    }
    void actualizarOrden(long idImagen, int orden) {
        jdbc.update("UPDATE public.imagen_anuncio SET orden=? WHERE id_imagen=?",orden,idImagen);
    }
    /** Como {@link #encolarReferencias(long)}, solo para las imagenes indicadas de esa novedad. */
    void encolarReferencias(long anuncioId, List<Long> idsImagen) {
        if (idsImagen.isEmpty()) return;
        jdbc.update("INSERT INTO public.anuncio_archivo_pendiente_borrado(referencia_archivo) SELECT referencia_archivo FROM public.imagen_anuncio WHERE id_anuncio=? AND id_imagen IN ("+marcas(idsImagen.size())+") ON CONFLICT (referencia_archivo) DO NOTHING",argumentos(anuncioId,idsImagen));
    }
    void quitarImagenes(long anuncioId, List<Long> idsImagen) {
        if (idsImagen.isEmpty()) return;
        jdbc.update("DELETE FROM public.imagen_anuncio WHERE id_anuncio=? AND id_imagen IN ("+marcas(idsImagen.size())+")",argumentos(anuncioId,idsImagen));
    }
    private static String marcas(int cantidad) { return String.join(",",java.util.Collections.nCopies(cantidad,"?")); }
    private static Object[] argumentos(long anuncioId, List<Long> ids) {
        var argumentos=new java.util.ArrayList<Object>();
        argumentos.add(anuncioId); argumentos.addAll(ids);
        return argumentos.toArray();
    }
    int cantidadImagenes(long id) {
        return jdbc.queryForObject("SELECT count(*) FROM public.imagen_anuncio WHERE id_anuncio=?",Integer.class,id);
    }
    int vigencia(long id, AnuncioDTO.Vigencia v) {
        return jdbc.update("UPDATE public.anuncio SET vigente_desde=?, vigente_hasta=? WHERE id_anuncio=?",v.vigenteDesde(),v.vigenteHasta(),id);
    }
    OffsetDateTime publicadoEn(long id) {
        return jdbc.query("SELECT publicado_en FROM public.anuncio WHERE id_anuncio=? FOR UPDATE",
                (rs,n) -> rs.getObject(1,OffsetDateTime.class),id).stream().findFirst().orElse(null);
    }
    List<Long> visibles() {
        return jdbc.queryForList("""
                SELECT a.id_anuncio FROM public.anuncio a
                WHERE a.posicion_carrusel IS NOT NULL AND (a.vigente_desde IS NULL OR a.vigente_desde <= CURRENT_TIMESTAMP)
                  AND (a.vigente_hasta IS NULL OR CURRENT_TIMESTAMP < a.vigente_hasta)
                ORDER BY a.posicion_carrusel
                """,Long.class);
    }
    boolean eliminar(long id) {
        var ids = jdbc.queryForList("SELECT id_anuncio FROM public.anuncio WHERE id_anuncio=? FOR UPDATE",Long.class,id);
        if (ids.isEmpty()) return false;
        encolarReferencias(id);
        jdbc.update("DELETE FROM public.imagen_anuncio WHERE id_anuncio=?",id);
        jdbc.update("DELETE FROM public.anuncio WHERE id_anuncio=?",id);
        return true;
    }
    /** Deja en la cola de borrado de Storage las referencias de todas las imagenes de la novedad. */
    void encolarReferencias(long anuncioId) {
        jdbc.update("INSERT INTO public.anuncio_archivo_pendiente_borrado(referencia_archivo) SELECT referencia_archivo FROM public.imagen_anuncio WHERE id_anuncio=? ON CONFLICT (referencia_archivo) DO NOTHING",anuncioId);
    }
    record Pendiente(long id, String referencia) { }
    Pendiente tomarPendiente() {
        return jdbc.query("SELECT id,referencia_archivo FROM public.anuncio_archivo_pendiente_borrado ORDER BY coalesce(ultimo_intento,creado_en),id FOR UPDATE SKIP LOCKED LIMIT 1",
                (rs,n) -> new Pendiente(rs.getLong(1),rs.getString(2))).stream().findFirst().orElse(null);
    }
    void completado(long id) { jdbc.update("DELETE FROM public.anuncio_archivo_pendiente_borrado WHERE id=?",id); }
    void fallido(long id) { jdbc.update("UPDATE public.anuncio_archivo_pendiente_borrado SET intentos=intentos+1,ultimo_intento=CURRENT_TIMESTAMP,ultimo_error='Error al borrar en almacenamiento' WHERE id=?",id); }
}
