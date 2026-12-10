package uy.edu.proyecto.backend.notificacion;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.util.Map;
import java.util.Optional;

import com.google.firebase.messaging.AndroidConfig;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import uy.edu.proyecto.backend.correo.CorreoException;
import uy.edu.proyecto.backend.correo.CorreoMensaje;
import uy.edu.proyecto.backend.correo.CorreoSender;
import uy.edu.proyecto.backend.dispositivo.DispositivoRepository;
import uy.edu.proyecto.backend.turno.TurnoFechasRepository;
import uy.edu.proyecto.backend.turno.TurnoFechasRepository.EnvioNotificacion;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class EnvioNotificacionDispatcherTest {

    /** 03/11/2026 10:00 en Montevideo (UTC-3). */
    private static final Clock RELOJ = Clock.fixed(
            Instant.parse("2026-11-03T13:00:00Z"), ZoneId.of("America/Montevideo"));
    private static final OffsetDateTime AHORA =
            OffsetDateTime.parse("2026-11-03T10:00:00-03:00");

    private static final PoliticaAndroidAviso POLITICA_SIETE_DIAS = new PoliticaAndroidAviso(
            "avisos_consultas", AndroidConfig.Priority.HIGH, 604_800_000L);

    @Mock
    private TurnoFechasRepository repository;

    @Mock
    private CorreoSender correoSender;

    @Mock
    private PushSender pushSender;

    @Mock
    private DispositivoRepository dispositivos;

    private EnvioNotificacionDispatcher dispatcher() {
        return new EnvioNotificacionDispatcher(repository, correoSender, pushSender, dispositivos, RELOJ);
    }

    @Test
    void marcaEnviadoSoloCuandoProveedorConfirmaLaEntrega() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("SUSPENSION", "CORREO", null)));
        when(repository.marcarEnvio(601L, "ENVIADO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(correoSender).enviar(new CorreoMensaje(
                "socio@example.com",
                "Turno suspendido",
                "Contenido de prueba"
        ));
        verify(repository).marcarEnvio(601L, "ENVIADO");
    }

    @ParameterizedTest
    @CsvSource({
            "AGENDA,Consulta agendada",
            "CANCELACION,Consulta cancelada",
            "SUSPENSION,Turno suspendido",
            "HISTORIA_ACTUALIZADA,Historia clínica actualizada",
            "RECORDATORIO,Recordatorio de consulta"
    })
    void elCorreoLlevaElTituloDelTipoYElContenidoGuardado(String tipo, String titulo) {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio(tipo, "CORREO", null)));
        when(repository.marcarEnvio(601L, "ENVIADO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(correoSender).enviar(new CorreoMensaje(
                "socio@example.com", titulo, "Contenido de prueba"));
    }

    @ParameterizedTest
    @CsvSource({
            "AGENDA,Consulta agendada",
            "CANCELACION,Consulta cancelada",
            "SUSPENSION,Turno suspendido"
    })
    void elPushDeLosOtrosTiposLlevaSoloTipoYNotificacionId(String tipo, String titulo) {
        // Aunque el envio traiga un atencionId, fuera de HISTORIA_ACTUALIZADA no viaja.
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio(tipo, "PUSH", "token-1", 12L)));
        when(repository.marcarEnvio(601L, "ENVIADO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(pushSender).enviar(
                "token-1",
                titulo,
                "Contenido de prueba",
                Map.of("tipo", tipo, "notificacionId", "701"),
                POLITICA_SIETE_DIAS
        );
        verify(repository).marcarEnvio(601L, "ENVIADO");
    }

    @Test
    void elPushDeHistoriaActualizadaLlevaElAtencionIdComoTexto() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("HISTORIA_ACTUALIZADA", "PUSH", "token-1", 12L)));
        when(repository.marcarEnvio(601L, "ENVIADO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(pushSender).enviar(
                "token-1",
                "Historia clínica actualizada",
                "Contenido de prueba",
                Map.of("tipo", "HISTORIA_ACTUALIZADA", "notificacionId", "701",
                        "atencionId", "12"),
                POLITICA_SIETE_DIAS
        );
        verify(repository).marcarEnvio(601L, "ENVIADO");
    }

    @Test
    void elPushDeHistoriaActualizadaSinAtencionNoLlevaLaClave() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("HISTORIA_ACTUALIZADA", "PUSH", "token-1", null)));
        when(repository.marcarEnvio(601L, "ENVIADO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(pushSender).enviar(
                "token-1",
                "Historia clínica actualizada",
                "Contenido de prueba",
                Map.of("tipo", "HISTORIA_ACTUALIZADA", "notificacionId", "701"),
                POLITICA_SIETE_DIAS
        );
        verify(repository).marcarEnvio(601L, "ENVIADO");
    }

    @Test
    void elCorreoDeHistoriaActualizadaNoCambiaConElAtencionId() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("HISTORIA_ACTUALIZADA", "CORREO", null, 12L)));
        when(repository.marcarEnvio(601L, "ENVIADO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(correoSender).enviar(new CorreoMensaje(
                "socio@example.com", "Historia clínica actualizada", "Contenido de prueba"));
        verifyNoInteractions(pushSender);
    }

    @Test
    void registraFalloCuandoNoHayProveedorOperativo() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("SUSPENSION", "CORREO", null)));
        doThrow(new CorreoException("sin proveedor"))
                .when(correoSender).enviar(any());
        when(repository.marcarEnvio(601L, "FALLIDO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(repository).marcarEnvio(601L, "FALLIDO");
        verify(repository, never()).marcarEnvio(601L, "ENVIADO");
    }

    @Test
    void unaFallaInesperadaDelCorreoQuedaRegistradaComoFallidaEnVezDeSalirComoExcepcion() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("CANCELACION", "CORREO", null)));
        doThrow(new UnsupportedOperationException("proveedor caido"))
                .when(correoSender).enviar(any());
        when(repository.marcarEnvio(601L, "FALLIDO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(repository).marcarEnvio(601L, "FALLIDO");
        verify(repository, never()).marcarEnvio(601L, "ENVIADO");
    }

    @Test
    void unaFallaInesperadaDelPushQuedaRegistradaComoFallida() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("AGENDA", "PUSH", "token-1")));
        doThrow(new NullPointerException("respuesta vacia"))
                .when(pushSender).enviar(any(), any(), any(), any(), any());
        when(repository.marcarEnvio(601L, "FALLIDO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(repository).marcarEnvio(601L, "FALLIDO");
    }

    @Test
    void unPushSinTokenQuedaFallidoSinLlamarAlProveedor() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("AGENDA", "PUSH", " ")));
        when(repository.marcarEnvio(601L, "FALLIDO")).thenReturn(1);

        dispatcher().despachar(601L);

        verifyNoInteractions(pushSender);
        verify(repository).marcarEnvio(601L, "FALLIDO");
    }

    @Test
    void unPushQueElProveedorRechazaQuedaFallido() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("AGENDA", "PUSH", "token-1")));
        doThrow(new PushException("token vencido"))
                .when(pushSender).enviar(any(), any(), any(), any(), any());
        when(repository.marcarEnvio(601L, "FALLIDO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(repository).marcarEnvio(601L, "FALLIDO");
    }

    @Test
    void unPushConTokenNoRegistradoQuedaFallidoYDeshabilitaEseToken() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("AGENDA", "PUSH", "token-caido")));
        doThrow(new PushTokenNoRegistradoException("ya no esta registrado", null))
                .when(pushSender).enviar(any(), any(), any(), any(), any());
        when(dispositivos.deshabilitarPorToken("token-caido")).thenReturn(1);
        when(repository.marcarEnvio(601L, "FALLIDO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(dispositivos).deshabilitarPorToken("token-caido");
        verify(repository).marcarEnvio(601L, "FALLIDO");
        verify(repository, never()).marcarEnvio(601L, "ENVIADO");
    }

    @Test
    void unPushRechazadoPorOtraCausaNoDeshabilitaElToken() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("AGENDA", "PUSH", "token-1")));
        doThrow(new PushException("cuota excedida"))
                .when(pushSender).enviar(any(), any(), any(), any(), any());
        when(repository.marcarEnvio(601L, "FALLIDO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(repository).marcarEnvio(601L, "FALLIDO");
        verifyNoInteractions(dispositivos);
    }

    @Test
    void siNoSePuedeDeshabilitarElTokenElEnvioIgualQuedaFallido() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("AGENDA", "PUSH", "token-caido")));
        doThrow(new PushTokenNoRegistradoException("ya no esta registrado", null))
                .when(pushSender).enviar(any(), any(), any(), any(), any());
        when(dispositivos.deshabilitarPorToken("token-caido"))
                .thenThrow(new IllegalStateException("base no disponible"));
        when(repository.marcarEnvio(601L, "FALLIDO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(dispositivos).deshabilitarPorToken("token-caido");
        verify(repository).marcarEnvio(601L, "FALLIDO");
    }

    @Test
    void unCorreoQueFallaNoDeshabilitaNingunToken() {
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("AGENDA", "CORREO", null)));
        doThrow(new CorreoException("proveedor caido"))
                .when(correoSender).enviar(any());
        when(repository.marcarEnvio(601L, "FALLIDO")).thenReturn(1);

        dispatcher().despachar(601L);

        verifyNoInteractions(dispositivos);
    }

    @Test
    void informaSiElEnvioPersistidoNoExiste() {
        when(repository.buscarEnvio(601L)).thenReturn(Optional.empty());

        assertThrows(IllegalStateException.class, () -> dispatcher().despachar(601L));
    }

    @Test
    void despachaElSiguientePendienteDeCualquierTipo() {
        when(repository.bloquearSiguienteEnvioPendiente(AHORA)).thenReturn(Optional.of(601L));
        when(repository.buscarEnvio(601L))
                .thenReturn(Optional.of(envio("AGENDA", "CORREO", null)));
        when(repository.marcarEnvio(601L, "ENVIADO")).thenReturn(1);

        assertTrue(dispatcher().despacharSiguientePendiente());

        verify(repository).marcarEnvio(601L, "ENVIADO");
    }

    @Test
    void sinPendientesNoHaceNada() {
        when(repository.bloquearSiguienteEnvioPendiente(AHORA)).thenReturn(Optional.empty());

        assertFalse(dispatcher().despacharSiguientePendiente());

        verifyNoInteractions(correoSender, pushSender);
    }

    /**
     * El push de un recordatorio vence cuando empieza la consulta (fecha y hora de
     * Montevideo), con un minimo de 5 minutos. El reloj marca 03/11/2026 10:00.
     */
    @ParameterizedTest
    @CsvSource({
            "2026-11-04,10:00,86400000",
            "2026-11-03,11:00,3600000",
            "2026-11-05,10:00,172800000",
            "2026-11-03,10:02,300000",
            "2026-11-03,09:00,300000",
            "2026-12-13,10:00,2419200000"
    })
    void elPushDelRecordatorioVenceCuandoEmpiezaLaConsulta(
            String fecha, String hora, long ttlEsperadoMs) {
        when(repository.buscarEnvio(601L)).thenReturn(Optional.of(
                envioConInicio("RECORDATORIO", LocalDate.parse(fecha), LocalTime.parse(hora))));
        when(repository.marcarEnvio(601L, "ENVIADO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(pushSender).enviar(
                "token-1",
                "Recordatorio de consulta",
                "Contenido de prueba",
                Map.of("tipo", "RECORDATORIO", "notificacionId", "701"),
                new PoliticaAndroidAviso("avisos_consultas", AndroidConfig.Priority.HIGH, ttlEsperadoMs)
        );
    }

    @ParameterizedTest
    @CsvSource({"AGENDA", "CANCELACION", "SUSPENSION", "HISTORIA_ACTUALIZADA"})
    void elPushDeOtroTipoDuraSieteDiasAunqueLaConsultaEmpieceEnUnaHora(String tipo) {
        when(repository.buscarEnvio(601L)).thenReturn(Optional.of(
                envioConInicio(tipo, LocalDate.of(2026, 11, 3), LocalTime.of(11, 0))));
        when(repository.marcarEnvio(601L, "ENVIADO")).thenReturn(1);

        dispatcher().despachar(601L);

        verify(pushSender).enviar(
                eq("token-1"), any(), any(), any(), eq(POLITICA_SIETE_DIAS));
    }

    private EnvioNotificacion envioConInicio(String tipo, LocalDate fecha, LocalTime hora) {
        return new EnvioNotificacion(
                601L, 701L, tipo, "PUSH", "socio@example.com", "token-1",
                "Contenido de prueba", fecha, hora, hora.plusMinutes(20),
                "Cardiología", "Socio", null);
    }

    private EnvioNotificacion envio(String tipo, String canal, String token) {
        return envio(tipo, canal, token, null);
    }

    private EnvioNotificacion envio(String tipo, String canal, String token, Long atencionId) {
        return new EnvioNotificacion(
                601L, 701L, tipo, canal, "socio@example.com", token,
                "Contenido de prueba",
                LocalDate.of(2026, 10, 21),
                LocalTime.of(9, 0),
                LocalTime.of(9, 20),
                "Cardiología",
                "Socio",
                atencionId
        );
    }
}
