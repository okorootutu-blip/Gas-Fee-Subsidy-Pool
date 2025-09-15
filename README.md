# ⛽ Gas Fee Subsidy Pool

A decentralized autonomous organization (DAO) smart contract that provides gas fee subsidies to new and disadvantaged users on the Stacks blockchain.

## 🎯 Overview

This contract creates a community-funded pool that helps onboard new users by covering their transaction fees. Users can apply for eligibility, receive subsidies, and contribute to the pool to help others.

## ✨ Features

- 💰 **Community Funding**: Anyone can donate STX to the subsidy pool
- 📝 **User Registration**: Apply and get approved for gas fee subsidies  
- ⏰ **Cooldown System**: Prevents abuse with configurable waiting periods
- 📊 **Tiered Subsidies**: Dynamic subsidy amounts based on user history
- 🔒 **Admin Controls**: Contract owner can manage parameters and users
- 📈 **Analytics**: Track pool usage and distribution statistics

## 🚀 Usage

### For Users

#### 1. Apply for Subsidy 💌
```clarity
(contract-call? .Gas-Fee-Subsidy-Pool apply-for-subsidy "New user needing help with transaction fees")
```

#### 2. Request Gas Subsidy 🎁
Once approved and registered:
```clarity
(contract-call? .Gas-Fee-Subsidy-Pool request-gas-subsidy)
```

#### 3. Check Eligibility ✅
```clarity
(contract-call? .Gas-Fee-Subsidy-Pool is-eligible-for-subsidy 'SP1234...)
```

### For Contributors

#### Donate to Pool 💝
```clarity
(contract-call? .Gas-Fee-Subsidy-Pool donate-to-pool u5000000)
```

#### Fund Pool 🏦
```clarity
(contract-call? .Gas-Fee-Subsidy-Pool fund-pool u5000000)
```

### Read-Only Functions 👀

- `get-pool-balance`: Current pool balance
- `get-user-info`: User registration details
- `get-application-info`: Application status
- `calculate-subsidy-amount`: Subsidy amount for user
- `get-contract-stats`: Overall contract statistics

## ⚙️ Configuration

### Default Parameters
- **Min Subsidy**: 1,000,000 μSTX (1 STX)
- **Max Subsidy**: 10,000,000 μSTX (10 STX) 
- **Cooldown Period**: 144 blocks (~24 hours)
- **Registration Fee**: 500,000 μSTX (0.5 STX)

### Admin Functions 👑
Only contract owner can:
- Register approved users
- Update subsidy parameters  
- Deactivate users
- Emergency withdraw funds

## 💡 How It Works

1. **Application**: Users apply with a reason for needing subsidies
2. **Approval**: Contract owner reviews and registers eligible users
3. **Subsidy Request**: Registered users request subsidies (with cooldown)
4. **Distribution**: Pool automatically calculates and sends appropriate amount
5. **Community Funding**: Anyone can contribute to keep the pool funded

## 🛡️ Security

- Owner-only administrative functions
- Cooldown periods prevent spam
- Balance checks prevent over-distribution
- User eligibility verification
- Application approval system

## 📋 Error Codes

- `u100`: Owner only function
- `u101`: User not eligible  
- `u102`: Insufficient pool funds
- `u103`: Already registered
- `u104`: User not registered
- `u105`: Invalid amount
- `u106`: Cooldown period active

## 🏗️ Development

### Prerequisites
- Clarinet CLI
- Node.js
- Stacks blockchain testnet access

### Testing
```bash
clarinet test
```

### Deploy
```bash
clarinet deploy --testnet
```

## 🤝 Contributing

Help make blockchain more accessible! Contribute STX to the pool or help improve the contract.

---

*Built with ❤️ for the Stacks community*
