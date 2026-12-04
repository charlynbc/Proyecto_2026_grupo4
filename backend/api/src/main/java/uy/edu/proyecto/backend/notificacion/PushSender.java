package uy.edu.proyecto.backend.notificacion;

import java.util.Map;

/** Proveedor de notificaciones push, independiente de quien genera el contenido. */
public interface PushSender {

    /**
     * @param politica canal, prioridad y vigencia (TTL) con que se entrega el aviso.
     * @throws PushException si el proveedor no pudo entregar el mensaje.
     */
    void enviar(
            String token,
            String titulo,
            String cuerpo,
            Map<String, String> datos,
            PoliticaAndroidAviso politica);
}
