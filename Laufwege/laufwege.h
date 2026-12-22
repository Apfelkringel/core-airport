// Was `laufwege.rt` für die App bereitstellt.
#pragma once
#include <stdint.h>

typedef struct { int32_t quer, tief; } Ort;
typedef struct { Ort von, nach; } Schritt;
typedef struct { uint32_t breite, durchgang, reihentiefe, reihen, je_reihe, platzbreite, bahnabstand; } Masse;

Masse laufweg_masse(void);
Schritt laufweg_vorruecken(uint32_t nummer);
Schritt laufweg_hinaus(void);
Schritt laufweg_zurueck(uint32_t nummer);
