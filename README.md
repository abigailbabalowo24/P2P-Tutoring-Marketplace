# 🎓 P2P Tutoring Marketplace

A decentralized peer-to-peer tutoring marketplace built on Stacks blockchain using Clarity smart contracts. Connect tutors and students directly with secure escrow payments! 💰

## 🌟 Features

- 👨‍🏫 **Tutor Registration**: Tutors can register with their subject expertise and hourly rates
- 📅 **Session Booking**: Students can book tutoring sessions with automatic escrow
- 🔒 **Secure Payments**: Funds held in escrow until session completion
- ⏰ **Session Management**: Start, complete, cancel, and track sessions
- 💸 **Automatic Refunds**: Expired sessions automatically refund students
- 📊 **Platform Analytics**: Track total tutors, sessions, and earnings

## 🚀 Getting Started

### Prerequisites

- Clarinet CLI installed
- Stacks wallet for testing

### Installation

```bash
clarinet new tutoring-marketplace
cd tutoring-marketplace
```

Copy the contract code into `contracts/P2P-Tutoring-Marketplace.clar`

### Testing

```bash
clarinet console
```

## 📖 Usage Guide

### For Tutors 👨‍🏫

1. **Register as a tutor**:
   ```clarity
   (contract-call? .P2P-Tutoring-Marketplace register-tutor "Mathematics" u50)
   ```

2. **Update availability**:
   ```clarity
   (contract-call? .P2P-Tutoring-Marketplace update-availability true)
   ```

3. **Update hourly rate**:
   ```clarity
   (contract-call? .P2P-Tutoring-Marketplace update-hourly-rate u75)
   ```

4. **Start a booked session**:
   ```clarity
   (contract-call? .P2P-Tutoring-Marketplace start-session u1)
   ```

### For Students 🎓

1. **Book a session**:
   ```clarity
   (contract-call? .P2P-Tutoring-Marketplace book-session u1 u2)
   ```

2. **Complete a session** (releases payment):
   ```clarity
   (contract-call? .P2P-Tutoring-Marketplace complete-session u1)
   ```

3. **Cancel a session** (before it starts):
   ```clarity
   (contract-call? .P2P-Tutoring-Marketplace cancel-session u1)
   ```

### Read-Only Functions 📊

- **Get tutor info**: `(contract-call? .P2P-Tutoring-Marketplace get-tutor u1)`
- **Get session details**: `(contract-call? .P2P-Tutoring-Marketplace get-session u1)`
- **Platform statistics**: `(contract-call? .P2P-Tutoring-Marketplace get-platform-stats)`
