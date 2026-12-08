// EZFeedAI: the AI request shapes and answer checks, in plain Swift with Foundation only.
//
// Filled from build step 3. A request type can hold only the fields rule N10 allows (never a
// date, time or profile detail). Every answer passes CEO-8's checks before the app uses it. The
// app's AI gateway (ENG-T10) is the only caller of Anthropic's package.
import EZFeedRules
