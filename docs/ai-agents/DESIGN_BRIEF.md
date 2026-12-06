# DESIGN_BRIEF — AI Agents

Réutiliser NotchActionStyle, NotchModeButton, notchPanel, la navigation et les fenêtres multi-écrans existantes. Liste compacte, fond sombre natif, accents de statut, aucun dégradé ni asset importé. Conserver les listes et comportements de consultation existants.

SF Symbols et libellés accessibles ; les états ont un texte et une icône, pas seulement une couleur. Les changements de l'indicateur fermé respectent accessibilityReduceMotion. Aucune animation périodique ajoutée. Formulaires SwiftUI groupés, fenêtres de détails et de confirmation redimensionnables ; commandes sélectionnables et retours à la ligne.

Les permissions occupent une carte prioritaire défilante avec expiration visible. Aucun bouton d'approbation générale ni décision depuis une bannière système. Les informations indisponibles sont nommées explicitement. Les préférences Notch existantes et la géométrie multi-écrans ne sont pas remplacées.

La compilation ne valide pas VoiceOver, l'apparence sur écran externe ni la lisibilité des commandes très longues : ces vérifications manuelles sont suivies dans le rapport de validation.
