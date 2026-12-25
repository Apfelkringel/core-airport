// Schreibt die Werte der bewiesenen Bibliothek als C-Quelle. Für Linux baut Rattle noch keine Bibliothek, der Beweis gilt aber für diese Werte.
#include "laufwege.h"
#include <stdio.h>

static void schritt(Schritt s) { printf("{{%d, %d}, {%d, %d}}", s.von.quer, s.von.tief, s.nach.quer, s.nach.tief); }

int main(void) {
    Masse m = laufweg_masse();
    uint32_t plaetze = m.reihen * m.je_reihe;
    puts("// Erzeugt von bauen.sh aus der bewiesenen Bibliothek. Nicht von Hand ändern.\n#include \"../laufwege.h\"\n");
    printf("Masse laufweg_masse(void) { return (Masse){%u, %u, %u, %u, %u, %u, %u}; }\n\n",
           m.breite, m.durchgang, m.reihentiefe, m.reihen, m.je_reihe, m.platzbreite, m.bahnabstand);
    puts("Schritt laufweg_vorruecken(uint32_t nummer) {\n    static const Schritt schritte[] = {");
    for (uint32_t n = 0; n < plaetze; n++) { printf("        "); schritt(laufweg_vorruecken(n)); puts(","); }
    printf("    };\n    return schritte[nummer < %u ? nummer : %u];\n}\n\n", plaetze, plaetze - 1);
    printf("Schritt laufweg_hinaus(void) { return (Schritt)"); schritt(laufweg_hinaus()); puts("; }\n");
    printf("Schritt laufweg_zurueck(uint32_t nummer) { return nummer == 0 ? (Schritt)"); schritt(laufweg_zurueck(0));
    printf(" : (Schritt)"); schritt(laufweg_zurueck(1)); puts("; }");
}
