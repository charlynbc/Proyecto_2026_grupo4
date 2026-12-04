package uy.edu.proyecto.backend.integracion;

import static org.junit.jupiter.api.Assertions.assertEquals;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;

import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.test.context.TestPropertySource;

import uy.edu.proyecto.backend.notificacion.PoliticaAndroidAviso;

/** Con la antelacion configurada en 1 hora la ventana del recordatorio cambia. */
@TestPropertySource(properties = "app.parametros.recordatorio-antelacion-horas=1")
class RecordatorioAntelacion1IT extends RecordatorioITBase {

    @Test
    void unaConsultaQueEmpiezaEn1HoraYSeAgendoHaceUnDiaGeneraElRecordatorio() {
        reloj.fijar(diaDelTurno().atTime(9, 0));
        consultaAgendadaEn(diaDelTurno().minusDays(1).atTime(9, 0));

        proceso.generarRecordatorios();

        assertEquals(1, recordatorios());
    }

    @Test
    void unaConsultaQueEmpiezaEn2HorasTodaviaNoGeneraRecordatorio() {
        reloj.fijar(diaDelTurno().atTime(8, 0));
        consultaAgendadaEn(diaDelTurno().minusDays(1).atTime(8, 0));

        proceso.generarRecordatorios();

        assertEquals(0, recordatorios());
    }

    /** El TTL del push es lo que falta hasta el inicio de la consulta: con la antelacion en 1 hora faltan 60 minutos. */
    @Test
    void elPushDelRecordatorioConAntelacionDe1HoraVenceEn1Hora() {
        reloj.fijar(diaDelTurno().atTime(9, 0));
        consultaAgendadaEn(diaDelTurno().minusDays(1).atTime(9, 0));
        jdbc.update("INSERT INTO dispositivo_push (id_socio, token) VALUES (?, ?)",
                idSocio1, "token-recordatorio");

        proceso.generarRecordatorios();
        poller.despacharPendientes();

        ArgumentCaptor<PoliticaAndroidAviso> politica =
                ArgumentCaptor.forClass(PoliticaAndroidAviso.class);
        verify(pushSender).enviar(
                eq("token-recordatorio"), eq("Recordatorio de consulta"), any(), any(),
                politica.capture());
        assertEquals(3_600_000L, politica.getValue().ttlMilisegundos());
    }
}
