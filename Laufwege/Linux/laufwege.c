// Erzeugt von bauen.sh aus der bewiesenen Bibliothek. Nicht von Hand ändern.
#include "../laufwege.h"

Masse laufweg_masse(void) { return (Masse){104, 40, 54, 6, 3, 32, 156}; }

Schritt laufweg_vorruecken(uint32_t nummer) {
    static const Schritt schritte[] = {
        {{52, 38}, {20, 38}},
        {{84, 38}, {52, 38}},
        {{84, 92}, {84, 38}},
        {{52, 92}, {84, 92}},
        {{20, 92}, {52, 92}},
        {{20, 146}, {20, 92}},
        {{52, 146}, {20, 146}},
        {{84, 146}, {52, 146}},
        {{84, 200}, {84, 146}},
        {{52, 200}, {84, 200}},
        {{20, 200}, {52, 200}},
        {{20, 254}, {20, 200}},
        {{52, 254}, {20, 254}},
        {{84, 254}, {52, 254}},
        {{84, 308}, {84, 254}},
        {{52, 308}, {84, 308}},
        {{20, 308}, {52, 308}},
        {{20, 480}, {20, 308}},
    };
    return schritte[nummer < 18 ? nummer : 17];
}

Schritt laufweg_hinaus(void) { return (Schritt){{20, 38}, {20, -20}}; }

Schritt laufweg_zurueck(uint32_t nummer) { return nummer == 0 ? (Schritt){{-26, -20}, {-26, 348}} : (Schritt){{-26, 348}, {20, 348}}; }
