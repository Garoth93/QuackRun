import Foundation

// Species 1: the duckling. Data only; drawings in the app (`DuckArt`).

public extension Species {
    static let duck = Species(
        id: "duck",
        name: "Paperella",
        defaultPetName: "Paperella",
        levels: [
            SpeciesLevel("Uovo", minKm: 0),
            SpeciesLevel("Anatroccolo", minKm: 20),
            SpeciesLevel("Paperella", minKm: 150),
            SpeciesLevel("Anatra", minKm: 500),
            SpeciesLevel("Maratoneta", minKm: 1000)
        ],
        feeds: [.run, .ride],
        hunger: HungerRules(mealHeartHours: [20, 44, 68], cuddleHours: 24, cuddleBonus: 1),
        moodNames: [
            .sad: "Triste",
            .hungry: "Affamata",
            .calm: "Tranquilla",
            .happy: "Felice",
            .ecstatic: "Felicissima"
        ],
        phrases: [
            .sad: [
                "Mi hai dimenticata… sto contando le piastrelle.",
                "Le mie piume hanno perso la verve.",
                "Ho scritto una poesia triste. Fa così: «quack».",
                "Anche il laghetto mi ha visualizzata e non risposto.",
                "Sono una paperella di gomma senza vasca.",
                "Torna a correre, ti prego. Mi annoio a morte."
            ],
            .hungry: [
                "Il mio stomaco fa quack più forte di me.",
                "Sto sognando chilometri al forno.",
                "Un 5K? Anche un 3K. Anche il giro dell'isolato.",
                "Ho mangiato una briciola immaginaria. Non bastava.",
                "Se pedali, io mangio. È scienza.",
                "Sento profumo di scarpe da corsa… o è la fame?"
            ],
            .calm: [
                "Tutto ok, sto galleggiando.",
                "Mood di oggi: laghetto calmo.",
                "Faccio stretching delle ali, non si sa mai.",
                "Ho contato le nuvole: sette e mezza.",
                "Sto bene, ma un giretto non mi dispiacerebbe.",
                "Quack. Era un quack rilassato."
            ],
            .happy: [
                "Che bella uscita! Ho il fiatone (e non ho corso io).",
                "Le mie piume brillano di endorfine.",
                "Siamo un team: tu corri, io festeggio.",
                "Oggi mi sento una paperella da podio.",
                "Quack quack! Vuol dire grazie.",
                "Il mio cuore batte a cadenza 180."
            ],
            .ecstatic: [
                "SONO LA PAPERELLA PIÙ FELICE DEL MONDO!",
                "Nutrita e coccolata: posso volare? (No.)",
                "Faccio la ola da sola!",
                "Felicità livello: maratona sotto le tre ore.",
                "Ballo il quack-quack-step!",
                "Ti voglio bene quanto a un laghetto pulito."
            ]
        ],
        accessories: [
            AccessoryRule("raincoat", name: "Impermeabile giallo", slots: [.body, .head], when: .raining),
            AccessoryRule("ski", name: "Sci", slots: [.feet], when: .months([12, 1, 2, 3])),
            AccessoryRule("sunglasses", name: "Occhiali da sole", slots: [.eyes], when: .temperatureAtLeast(25)),
            AccessoryRule("scarf", name: "Sciarpa", slots: [.neck], when: .temperatureAtMost(8)),
            AccessoryRule("raceShirt", name: "Maglia da gara", slots: [.body], when: .weekday(1)),
            AccessoryRule("medal", name: "Medaglia di Copenhagen", slots: [.chest], when: .afterMilestone(Milestone.copenhagenID))
        ],
        unlock: .always,
        countsHistory: true,
        accentHex: "#FFB703",
        blurb: "Mangia chilometri di corsa e bici. Se salti un paio di giorni si intristisce."
    )
}
