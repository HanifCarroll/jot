import Foundation

public enum CuratedPromptBank {
    public static let all: [PromptItem] = [
        // Tensions (EN)
        PromptItem(id: "curated-en-01", text: "What are you postponing right now that would feel lighter once decided?", language: .en, category: "tensions", source: .curated),
        PromptItem(id: "curated-en-02", text: "What decision are you quietly reopening that you already settled once, and what changed?", language: .en, category: "tensions", source: .curated),
        PromptItem(id: "curated-en-03", text: "What did you change your mind about recently, and what convinced you?", language: .en, category: "tensions", source: .curated),
        PromptItem(id: "curated-en-04", text: "Where are your actions today out of alignment with what you say matters most?", language: .en, category: "tensions", source: .curated),
        PromptItem(id: "curated-en-05", text: "What feels urgent right now that will not matter a month from today?", language: .en, category: "tensions", source: .curated),
        PromptItem(id: "curated-en-06", text: "What excuse have you caught yourself repeating this week?", language: .en, category: "tensions", source: .curated),

        // Energy (EN)
        PromptItem(id: "curated-en-07", text: "If you repeated today fifty times, what would improve and what would wear you down?", language: .en, category: "energy", source: .curated),
        PromptItem(id: "curated-en-08", text: "What drained your energy faster than it should have over the last 48 hours?", language: .en, category: "energy", source: .curated),
        PromptItem(id: "curated-en-09", text: "What gave you clear momentum recently, and how can you set up more of it?", language: .en, category: "energy", source: .curated),
        PromptItem(id: "curated-en-10", text: "What felt surprisingly easy today, and why do you think that was?", language: .en, category: "energy", source: .curated),
        PromptItem(id: "curated-en-11", text: "How does your body feel right now, and what is it asking for that you have been ignoring?", language: .en, category: "energy", source: .curated),
        PromptItem(id: "curated-en-12", text: "What routine or habit has been helping you most over the last two weeks?", language: .en, category: "energy", source: .curated),

        // Judgment (EN)
        PromptItem(id: "curated-en-13", text: "What problem are you overcomplicating that probably has a much simpler version?", language: .en, category: "judgment", source: .curated),
        PromptItem(id: "curated-en-14", text: "What trade-off did you make recently that most people in your field would have handled differently?", language: .en, category: "judgment", source: .curated),
        PromptItem(id: "curated-en-15", text: "What standard or criterion are you raising right now, and what no longer passes your bar?", language: .en, category: "judgment", source: .curated),
        PromptItem(id: "curated-en-16", text: "What half-formed idea keeps coming back to you, and what is the smallest way to test it?", language: .en, category: "judgment", source: .curated),
        PromptItem(id: "curated-en-17", text: "What did you see someone else build or do recently that sharpened your taste?", language: .en, category: "judgment", source: .curated),
        PromptItem(id: "curated-en-18", text: "If you had to explain a recent choice to a sharp peer in two minutes, what is the core reasoning?", language: .en, category: "judgment", source: .curated),

        // Blind Spots (EN)
        PromptItem(id: "curated-en-19", text: "What important area of your life have you barely thought about in the last two weeks?", language: .en, category: "blind spots", source: .curated),
        PromptItem(id: "curated-en-20", text: "Who have you been meaning to reach out to, and what is stopping you from messaging them today?", language: .en, category: "blind spots", source: .curated),
        PromptItem(id: "curated-en-21", text: "What conversation from the last few days is still sticking with you, and why?", language: .en, category: "blind spots", source: .curated),
        PromptItem(id: "curated-en-22", text: "What assumption are you treating as fixed that might actually be optional?", language: .en, category: "blind spots", source: .curated),
        PromptItem(id: "curated-en-23", text: "What are you getting right lately that you have not stopped to notice?", language: .en, category: "blind spots", source: .curated),
        PromptItem(id: "curated-en-24", text: "If a sharp friend watched your last seven days on fast-forward, what would they ask you about first?", language: .en, category: "blind spots", source: .curated),

        // Spanish Prompts (ES)
        PromptItem(id: "curated-es-01", text: "¿Qué decisión tenés pendiente que podrías simplificar hoy?", language: .es, category: "tensions", source: .curated),
        PromptItem(id: "curated-es-02", text: "¿Qué estás evitando encarar esta semana aunque sabés exactamente qué hay que hacer?", language: .es, category: "tensions", source: .curated),
        PromptItem(id: "curated-es-03", text: "¿Qué momento de hoy te dio más energía o claridad, y qué te la sacó?", language: .es, category: "energy", source: .curated),
        PromptItem(id: "curated-es-04", text: "¿Cómo venís de descanso, movimiento y cabeza en los últimos días?", language: .es, category: "energy", source: .curated),
        PromptItem(id: "curated-es-05", text: "¿Qué decisión de trabajo o de diseño tomaste hace poco que hoy defenderías con claridad?", language: .es, category: "judgment", source: .curated),
        PromptItem(id: "curated-es-06", text: "¿Qué estás haciendo de forma complicada cuando existe una versión mucho más directa?", language: .es, category: "judgment", source: .curated),
        PromptItem(id: "curated-es-07", text: "¿Con quién te gustaría charlar sin apuro esta semana que venís postergando?", language: .es, category: "blind spots", source: .curated),
        PromptItem(id: "curated-es-08", text: "¿Qué tema importante dejaste de mencionar últimamente aunque sigue ahí?", language: .es, category: "blind spots", source: .curated)
    ]
}
