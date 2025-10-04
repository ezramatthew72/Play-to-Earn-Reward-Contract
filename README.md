# 🎮 Play-to-Earn Reward Contract

A **Clarity smart contract** that enables game developers to reward players with fungible tokens based on their gaming performance. Perfect for building engaging Web3 gaming experiences! 🚀

## 🌟 Features

- **🎯 Multiple Game Types**: Support for puzzle, arcade, and strategy games
- **🏆 Dynamic Rewards**: Token rewards based on player performance and game difficulty  
- **📊 Player Progression**: Level system with score-based advancement
- **🎁 Bonus System**: Time-based bonus multipliers for active players
- **🔒 Secure Claims**: Protected reward claiming with expiration handling
- **👑 Leaderboards**: Track top performing players
- **⚡ Batch Operations**: Claim multiple rewards in a single transaction
- **🏟️ Tournament System**: Competitive tournaments with entry fees and prize pools
- **🔥 Daily Streak Rewards**: Progressive rewards for consecutive daily logins

## 🚀 Quick Start

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts

### Setup

1. **Clone the repository**
```bash
git clone <your-repo-url>
cd Play-to-Earn-Reward-Contract
```

2. **Initialize the contract** (Contract Owner Only)
```clarity
(contract-call? .play-to-earn-reward-contract initialize-contract u100000)
```

3. **Register as a player**
```clarity
(contract-call? .play-to-earn-reward-contract register-player)
```

## 🎮 How to Play

### 1️⃣ Register as Player
```clarity
(contract-call? .play-to-earn-reward-contract register-player)
```

### 2️⃣ Submit Game Scores
```clarity
;; Submit a puzzle game score
(contract-call? .play-to-earn-reward-contract submit-game-score "puzzle" u150)

;; Submit an arcade game score  
(contract-call? .play-to-earn-reward-contract submit-game-score "arcade" u75)

;; Submit a strategy game score
(contract-call? .play-to-earn-reward-contract submit-game-score "strategy" u300)
```

### 3️⃣ Claim Your Rewards
```clarity
;; Claim single reward
(contract-call? .play-to-earn-reward-contract claim-reward u1)

;; Batch claim multiple rewards
(contract-call? .play-to-earn-reward-contract batch-claim-rewards (list u1 u2 u3))
```

## 🔥 Daily Streak Rewards

### Claim Your Daily Reward
```clarity
(contract-call? .play-to-earn-reward-contract claim-daily-streak-reward)
```

### Check Your Streak
```clarity
;; Get full streak data
(contract-call? .play-to-earn-reward-contract get-player-streak tx-sender)

;; Get current streak count
(contract-call? .play-to-earn-reward-contract get-current-streak tx-sender)

;; See your next reward
(contract-call? .play-to-earn-reward-contract get-next-streak-reward tx-sender)
```

## 🏟️ Tournament System

### 1️⃣ Create Tournament (Owner Only)
```clarity
(contract-call? .play-to-earn-reward-contract create-tournament 
  "Weekly Championship" "puzzle" u100 u20 u1000)
```

### 2️⃣ Join Tournament
```clarity
(contract-call? .play-to-earn-reward-contract join-tournament u1)
```

### 3️⃣ Submit Tournament Score
```clarity
(contract-call? .play-to-earn-reward-contract submit-tournament-score u1 u250)
```

### 4️⃣ Finalize Tournament (Owner Only)
```clarity
(contract-call? .play-to-earn-reward-contract finalize-tournament u1)
```

## 🎲 Game Types

| Game Type | 🎯 Base Multiplier | 📊 Min Score | 💰 Max Reward |
|-----------|-------------------|--------------|---------------|
| **Puzzle** | 1x | 100 | 1,000 tokens |
| **Arcade** | 2x | 50 | 2,000 tokens |  
| **Strategy** | 3x | 200 | 5,000 tokens |

## 🔥 Streak Rewards System

Rewards increase with consecutive daily logins!

| Streak Days | 🎯 Multiplier | 💰 Reward (Base: 50 tokens) |
|-------------|--------------|---------------------------|
| **Day 1** | 1x | 50 tokens |
| **Day 2** | 2x | 100 tokens |
| **Day 3** | 3x | 150 tokens |
| **Day 4** | 4x | 200 tokens |
| **Day 5+** | 5x | 250 tokens (Max) |

### How It Works
- ✅ Claim once per day (144 blocks = ~1 day)
- 📈 Streak increases with consecutive daily claims
- ❌ Miss a day = streak resets to 1
- 🏆 Track your longest streak ever!

## 🏅 Player Levels

Level up by accumulating total scores across all games!

- **🥉 Level 1**: 0 - 1,000 points
- **🥈 Level 2**: 1,001 - 5,000 points  
- **🥇 Level 3**: 5,001 - 15,000 points
- **💎 Level 4**: 15,001 - 35,000 points
- **👑 Level 5**: 35,001+ points

## 💰 Reward System

### Base Rewards
```
Reward = Score × Base Rate × Game Multiplier
```

### 🎁 Bonus System
- **2x multiplier** when playing after 10+ blocks since last game
- Must achieve **2x minimum score** for the game type
- Automatically applied when conditions are met

## 📋 Key Functions

### Player Functions
- `register-player()` - Join the gaming ecosystem
- `submit-game-score(game-type, score)` - Record your game performance
- `claim-reward(game-id)` - Claim tokens for completed games
- `batch-claim-rewards(game-ids)` - Claim multiple rewards at once
- `join-tournament(tournament-id)` - Join a competitive tournament
- `submit-tournament-score(tournament-id, score)` - Submit score for tournament
- `claim-daily-streak-reward()` - Claim daily login reward and build streaks

### Read-Only Functions
- `get-player-stats(player)` - View player statistics
- `get-contract-stats()` - Check overall contract metrics
- `get-player-balance(player)` - Check token balance
- `get-unclaimed-rewards(player)` - See pending rewards
- `can-earn-bonus(player)` - Check bonus eligibility
- `get-tournament(tournament-id)` - View tournament details
- `get-tournament-participant(tournament-id, player)` - Check tournament participation
- `get-active-tournaments()` - List active tournaments
- `is-tournament-active(tournament-id)` - Check if tournament is active
- `get-player-streak(player)` - View complete streak statistics
- `get-current-streak(player)` - Check current consecutive days
- `get-longest-streak(player)` - See personal best streak
- `can-claim-streak-reward(player)` - Check if eligible to claim today
- `get-next-streak-reward(player)` - Preview next streak reward amount

### Owner Functions
- `initialize-contract(amount)` - Setup initial reward pool
- `add-game-type(type, multiplier, min-score, max-reward)` - Add new game types
- `add-reward-pool(amount)` - Increase available rewards
- `update-reward-rate(rate)` - Adjust base reward rate
- `pause-contract()` / `unpause-contract()` - Emergency controls
- `create-tournament(name, game-type, entry-fee, max-participants, duration)` - Create competitive tournaments
- `finalize-tournament(tournament-id)` - Complete tournament and distribute prizes
- `update-streak-base-reward(amount)` - Adjust base daily streak reward
- `update-max-streak-multiplier(multiplier)` - Set maximum streak multiplier

## 🔍 Example Usage

```clarity
;; Check if registered
(contract-call? .play-to-earn-reward-contract is-player-registered 'SP1234...)

;; View player stats
(contract-call? .play-to-earn-reward-contract get-player-stats tx-sender)

;; Check current level
(contract-call? .play-to-earn-reward-contract get-player-level tx-sender)

;; See unclaimed rewards
(contract-call? .play-to-earn-reward-contract get-unclaimed-rewards tx-sender)

;; Check bonus eligibility  
(contract-call? .play-to-earn-reward-contract can-earn-bonus tx-sender)

;; View tournament details
(contract-call? .play-to-earn-reward-contract get-tournament u1)

;; Check if tournament is active
(contract-call? .play-to-earn-reward-contract is-tournament-active u1)

;; Get active tournaments
(contract-call? .play-to-earn-reward-contract get-active-tournaments)

;; Check current streak
(contract-call? .play-to-earn-reward-contract get-current-streak tx-sender)

;; Check if can claim today
(contract-call? .play-to-earn-reward-contract can-claim-streak-reward tx-sender)

;; Preview next reward
(contract-call? .play-to-earn-reward-contract get-next-streak-reward tx-sender)
```

## 🛡️ Security Features

- **Owner-only functions** for critical operations
- **Registration validation** prevents duplicate accounts  
- **Score validation** ensures minimum requirements
- **Reward expiration** prevents indefinite claims
- **Pause functionality** for emergency situations
- **Balance checks** prevent over-distribution

## 🧪 Testing

Run the test suite to verify contract functionality:

```bash
clarinet test
```

## 📄 License

MIT License - Build amazing games! 🎮

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch
3. Commit your changes  
4. Push to the branch
5. Create a Pull Request

---

**Ready to build the next big Web3 game? Let's go! 🚀🎮**
