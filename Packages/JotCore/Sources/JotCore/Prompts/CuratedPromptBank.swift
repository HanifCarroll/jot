import Foundation

public enum CuratedPromptBank {
    public static let all: [PromptItem] = [
        // Reflection (EN)
        PromptItem(id: "curated-en-01", text: "What has been quietly taking up space in the back of your mind today?", language: .en, category: "reflection", source: .curated),
        PromptItem(id: "curated-en-02", text: "What felt surprisingly easy today, and why do you think that was?", language: .en, category: "reflection", source: .curated),
        PromptItem(id: "curated-en-03", text: "If you repeated today fifty times, what would improve and what would wear you down?", language: .en, category: "reflection", source: .curated),
        PromptItem(id: "curated-en-04", text: "What are you postponing right now that would feel lighter once decided?", language: .en, category: "reflection", source: .curated),
        PromptItem(id: "curated-en-05", text: "What did you change your mind about recently?", language: .en, category: "reflection", source: .curated),

        // Life (EN)
        PromptItem(id: "curated-en-06", text: "How does your body feel right now—rested, tense, restless, or grounded?", language: .en, category: "life", source: .curated),
        PromptItem(id: "curated-en-07", text: "What small detail in your surroundings caught your attention today?", language: .en, category: "life", source: .curated),
        PromptItem(id: "curated-en-08", text: "What would make the rest of today feel genuinely well spent?", language: .en, category: "life", source: .curated),
        PromptItem(id: "curated-en-09", text: "What habit has been helping you most over the last couple of weeks?", language: .en, category: "life", source: .curated),

        // Curiosity (EN)
        PromptItem(id: "curated-en-10", text: "What rabbit hole or random question made you curious lately?", language: .en, category: "curiosity", source: .curated),
        PromptItem(id: "curated-en-11", text: "What is something ordinary you saw today that most people walk right past?", language: .en, category: "curiosity", source: .curated),
        PromptItem(id: "curated-en-12", text: "What skill or craft would you spend a month learning purely for the joy of it?", language: .en, category: "curiosity", source: .curated),
        PromptItem(id: "curated-en-13", text: "What book, conversation, or video lingered with you this week?", language: .en, category: "curiosity", source: .curated),

        // Gratitude (EN)
        PromptItem(id: "curated-en-14", text: "Who made your week a little smoother or warmer without knowing it?", language: .en, category: "gratitude", source: .curated),
        PromptItem(id: "curated-en-15", text: "What small comfort are you enjoying right now?", language: .en, category: "gratitude", source: .curated),
        PromptItem(id: "curated-en-16", text: "What went better than you expected over the last 24 hours?", language: .en, category: "gratitude", source: .curated),

        // Creativity (EN)
        PromptItem(id: "curated-en-17", text: "If you had an unscheduled afternoon with zero obligations, what would you make or explore?", language: .en, category: "creativity", source: .curated),
        PromptItem(id: "curated-en-18", text: "What half-formed idea keeps coming back to you?", language: .en, category: "creativity", source: .curated),
        PromptItem(id: "curated-en-19", text: "What problem are you overcomplicating that probably has a much simpler version?", language: .en, category: "creativity", source: .curated),

        // Relationships (EN)
        PromptItem(id: "curated-en-20", text: "Who have you been meaning to reach out to just to check in?", language: .en, category: "relationships", source: .curated),
        PromptItem(id: "curated-en-21", text: "What conversation from the last few days is still sticking with you?", language: .en, category: "relationships", source: .curated),
        PromptItem(id: "curated-en-22", text: "When did you feel most understood recently?", language: .en, category: "relationships", source: .curated),

        // Spanish Prompts (ES)
        PromptItem(id: "curated-es-01", text: "¿Qué momento del día de hoy te dio más calma o energía?", language: .es, category: "life", source: .curated),
        PromptItem(id: "curated-es-02", text: "¿Qué pensamiento se te viene repitiendo esta semana?", language: .es, category: "reflection", source: .curated),
        PromptItem(id: "curated-es-03", text: "¿Qué detalle cotidiano te llamó la atención hoy mientras caminabas o hacías otra cosa?", language: .es, category: "curiosity", source: .curated),
        PromptItem(id: "curated-es-04", text: "¿Con quién te gustaría charlar sin apuro esta semana?", language: .es, category: "relationships", source: .curated),
        PromptItem(id: "curated-es-05", text: "¿Qué cosa simple disfrutaste hoy sin mirar el reloj?", language: .es, category: "gratitude", source: .curated),
        PromptItem(id: "curated-es-06", text: "¿Qué decisión tenés pendiente que podrías simplificar hoy?", language: .es, category: "reflection", source: .curated),
        PromptItem(id: "curated-es-07", text: "Si tuvieras dos horas libres ahora mismo sin pantallas, ¿qué harías?", language: .es, category: "creativity", source: .curated),
        PromptItem(id: "curated-es-08", text: "¿Cómo describirías tu estado de ánimo en este momento en voz alta?", language: .es, category: "life", source: .curated)
    ]
}
