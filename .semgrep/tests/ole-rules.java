// Casos de prueba para .semgrep/ole-rules.yml (no es código de la aplicación).
package tests;

import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;

@RestController
public class OleRulesTest {

    // ruleid: ole-identidad-desde-header-java
    @GetMapping("/subscriptions")
    public String suscripciones(@RequestHeader("x-user") String user) {
        return user;
    }

    // ruleid: ole-identidad-desde-header-java
    @GetMapping("/kyc")
    public String kyc(@RequestHeader(value = "X-User-Id", required = true) String user) {
        return user;
    }

    @GetMapping("/perfil")
    public String perfil(HttpServletRequest req) {
        // ruleid: ole-identidad-desde-header-java
        String user = req.getHeader("x-user");
        return user;
    }

    // ok: ole-identidad-desde-header-java
    @GetMapping("/traza")
    public String traza(@RequestHeader("x-request-id") String id) {
        return id;
    }
}
