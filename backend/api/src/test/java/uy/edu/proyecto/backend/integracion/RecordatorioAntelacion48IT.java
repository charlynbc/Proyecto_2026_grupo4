package uy.edu.proyecto.backend.integracion;

import static org.junit.jupiter.api.Assertions.assertEquals;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;

import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.test.context.TestPropertySource;

import uy.edu.proyecto.backend.notificacion.PoliticaAndroidAviso;

/** Con la antelacion configurada en 48 horas la ventana del recordatorio cambia. */
@TestPropertySource(properties = "app.parametros.recordatorio-antelacion-horas=48")
class RecordatorioAntelacion48IT extends RecordatorioITBase {

    @Test
    void unaConsultaQueEmpiezaEn47HorasYSeAgendoHaceCincoDiasGeneraElRecordatorio() {
        reloj.fijar(diaDelTurno().minusDays(2).atTime(11, 0));
        consultaAgendadaEn(diaDelTurno().minusDays(5).atTime(11, 0));

        proceso.generarRecordatorios();

        assertEquals(1, recordatorios());
    }

    @Test
    void unaConsultaQueEmpiezaEn49HorasTodaviaNoGeneraRecordatorio() {
        reloj.fijar(diaDelTurno().minusDays(2).atTime(9, 0));
        consultaAgendadaEn(diaDelTurno().minusDays(5).atTime(9, 0));

        proceso.generarRecordatorios();

        assertEquals(0, recordatorios());
    }

    /** El TTL del push es lo que falta hasta el inicio de la consulta: el recordatorio sale 47 horas antes del inicio (10:00). */
    @Test
    void elPushDelRecordatorioConAntelacionDe48HorasVenceEn47Horas() {
        reloj.fijar(diaDelTurno().minusDays(2).atTime(11, 0));
        consultaAgendadaEn(diaDelTurno().minusDays(5).atTime(11, 0));
        jdbc.update("INSERT INTO dispositivo_push (id_socio, token) VALUES (?, ?)",
                idSocio1, "token-recordatorio");

        proceso.generarRecordatorios();
        poller.despacharPendientes();

        ArgumentCaptor<PoliticaAndroidAviso> politica =
                ArgumentCaptor.forClass(PoliticaAndroidAviso.class);
        verify(pushSender).enviar(
                eq("token-recordatorio"), eq("Recordatorio de consulta"), any(), any(),
                politica.capture());
        assertEquals(169_200_000L, politica.getValue().ttlMilisegundos());
    }
}
