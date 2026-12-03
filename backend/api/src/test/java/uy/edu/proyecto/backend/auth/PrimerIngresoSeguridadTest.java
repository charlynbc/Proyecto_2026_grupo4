package uy.edu.proyecto.backend.auth;

import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

import uy.edu.proyecto.backend.config.SecurityConfig;
import uy.edu.proyecto.backend.config.SecurityErrorHandler;

@WebMvcTest(controllers = PrimerIngresoController.class)
@Import({SecurityConfig.class, SecurityErrorHandler.class})
@TestPropertySource(properties = "app.cors.allowed-origin=http://localhost:5173")
class PrimerIngresoSeguridadTest {

    @Autowired
    private MockMvc mockMvc;

    @MockitoBean
    private PrimerIngresoService service;

    @MockitoBean
    private JwtDecoder jwtDecoder;

    @Test
    void solicitarEnlaceEsPublico() throws Exception {
        when(service.solicitar(org.mockito.ArgumentMatchers.any()))
                .thenReturn(new SolicitudPrimerIngresoResponse("mensaje"));

        mockMvc.perform(
                        post("/api/auth/primer-ingreso/solicitar")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("""
                                        {"ci":"67890127","acceso":"SOCIO"}
                                        """)
                )
                .andExpect(status().isAccepted());
    }

    @Test
    void validarEnlaceEsPublicoYResponde200ConLosDatosDeContacto() throws Exception {
        when(service.validarEnlace(new ValidarEnlaceRequest("token")))
                .thenReturn(new DatosContactoEnlaceResponse(
                        "099111222", "098333444", "Av. Italia 1234"));

        mockMvc.perform(post("/api/auth/primer-ingreso/validar")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"token\":\"token\"}"))
                .andExpect(status().isOk())
                .andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(jsonPath("$.telefono1").value("099111222"))
                .andExpect(jsonPath("$.telefono2").value("098333444"))
                .andExpect(jsonPath("$.direccion").value("Av. Italia 1234"));

        verify(service).validarEnlace(new ValidarEnlaceRequest("token"));
    }

    @Test
    void validarEnlaceDevuelveNullEnTelefono2YDireccionSinOmitirLosCampos() throws Exception {
        when(service.validarEnlace(new ValidarEnlaceRequest("token")))
                .thenReturn(new DatosContactoEnlaceResponse("099111222", null, null));

        mockMvc.perform(post("/api/auth/primer-ingreso/validar")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"token\":\"token\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.telefono1").value("099111222"))
                .andExpect(jsonPath("$.telefono2").hasJsonPath())
                .andExpect(jsonPath("$.telefono2").isEmpty())
                .andExpect(jsonPath("$.direccion").hasJsonPath())
                .andExpect(jsonPath("$.direccion").isEmpty());
    }

    @Test
    void completarEnlaceEsPublico() throws Exception {
        when(service.completar(org.mockito.ArgumentMatchers.any()))
                .thenReturn(new CuentaActivadaResponse(
                        12L,
                        "67890127",
                        "Ana",
                        "Perez",
                        "SOCIO",
                        "ACTIVA",
                        true
                ));

        mockMvc.perform(
                        post("/api/auth/primer-ingreso/completar")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("""
                                        {
                                          "token":"token",
                                          "direccion":"Direccion",
                                          "telefono1":"099111222",
                                          "password":"claveSegura1"
                                        }
                                        """)
                )
                .andExpect(status().isOk());
    }
}
