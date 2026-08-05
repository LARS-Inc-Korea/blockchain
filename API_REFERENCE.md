# LARS Blockchain API Reference

**Base URL**: `https://api.lars-technologies.com/blockchain`  
**Authentication**: `X-API-Key` 헤더 (내부 API 키)  
**Content-Type**: `application/json`

---

## 🧠 Aivora — 감정 기록 API

### POST /emotions/record

사용자의 감정 분석 결과를 블록체인에 기록합니다.

**Request**
```json
{
  "userId": "user@example.com",
  "emotionData": {
    "emotion": "happy",
    "intensity": 0.95,
    "source": "text",
    "keywords": ["success", "achievement"]
  }
}
```

**Response** (201 Created)
```json
{
  "success": true,
  "message": "Emotion record created on blockchain",
  "record": {
    "recordId": "emotion-550e8400-e29b-41d4-a716-446655440000",
    "userId": "user@example.com",
    "timestamp": 1717929600000,
    "emotionHash": "sha256:abc123def456",
    "confidence": 0.95,
    "source": "text",
    "service": "aivora",
    "verified": false,
    "chaincodeTxID": "cc-tx-123"
  }
}
```

### GET /emotions/:userId

사용자의 전체 감정 기록 이력을 조회합니다.

**Parameters**
- `userId` (path): 사용자 ID

**Response** (200 OK)
```json
{
  "success": true,
  "userId": "user@example.com",
  "count": 42,
  "records": [
    {
      "recordId": "emotion-xxx",
      "userId": "user@example.com",
      "timestamp": 1717929600000,
      "emotionHash": "sha256:abc123",
      "confidence": 0.95,
      "source": "text",
      "service": "aivora",
      "verified": false
    }
  ]
}
```

### POST /emotions/:recordId/verify

감정 기록을 검증합니다 (관리자/전문가용).

**Parameters**
- `recordId` (path): 감정 레코드 ID

**Request**
```json
{
  "verifierId": "expert-789"
}
```

**Response** (200 OK)
```json
{
  "success": true,
  "message": "Emotion record verified",
  "record": {
    "recordId": "emotion-xxx",
    "verified": true,
    "verifierId": "expert-789",
    "verifiedTime": 1717929601000
  }
}
```

---

## 🎬 Luminaic — 추천 API

### POST /recommendations/record

추천을 블록체인에 기록합니다.

**Request**
```json
{
  "userId": "user@example.com",
  "recommendationData": {
    "itemId": "movie-12345",
    "itemType": "movie",
    "factors": {
      "AREA": 0.9,
      "DIFFICULTY": 0.7,
      "COST_RANGE": 0.5
    }
  }
}
```

**Response** (201 Created)
```json
{
  "success": true,
  "message": "Recommendation record created on blockchain",
  "record": {
    "recordId": "rec-550e8400-e29b-41d4-a716-446655440000",
    "userId": "user@example.com",
    "itemId": "movie-12345",
    "itemType": "movie",
    "recommendedAt": 1717929600000,
    "factorString": "{\"AREA\":0.9,\"DIFFICULTY\":0.7}",
    "userChoice": "pending",
    "service": "luminaic"
  }
}
```

### POST /recommendations/:recordId/feedback

사용자의 추천에 대한 피드백을 기록합니다.

**Parameters**
- `recordId` (path): 추천 레코드 ID

**Request**
```json
{
  "choice": "selected",
  "feedbackScore": 5
}
```

**Choice Values**
- `selected`: 추천 수락
- `skipped`: 건너뜀
- `rejected`: 거절

**Response** (200 OK)
```json
{
  "success": true,
  "message": "User feedback recorded on blockchain",
  "record": {
    "recordId": "rec-xxx",
    "userChoice": "selected",
    "feedbackScore": 5,
    "feedbackTime": 1717929602000
  }
}
```

### GET /recommendations/:userId

사용자의 전체 추천 이력을 조회합니다.

**Response** (200 OK)
```json
{
  "success": true,
  "userId": "user@example.com",
  "count": 127,
  "records": [
    {
      "recordId": "rec-xxx",
      "itemId": "movie-12345",
      "itemType": "movie",
      "userChoice": "selected",
      "feedbackScore": 5
    }
  ]
}
```

---

## 🚗 Rekora — 차량 기록 API

### POST /vehicles/installation

차량 랩핑 시공 기록을 저장합니다.

**Request**
```json
{
  "vin": "WBADT43452G808850",
  "installationData": {
    "filmSpec": {
      "type": "PPF",
      "manufacturer": "3M",
      "color": "clear"
    },
    "installerId": "installer-789",
    "cost": "150000",
    "qualityScore": 95,
    "photoHashes": [
      "sha256:photo1",
      "sha256:photo2"
    ]
  }
}
```

**Response** (201 Created)
```json
{
  "success": true,
  "message": "Vehicle installation record created on blockchain",
  "record": {
    "recordId": "vehicle-xxx",
    "vin": "WBADT43452G808850",
    "filmSpecHash": "sha256:spec123",
    "installerId": "installer-789",
    "installedAt": 1717929600000,
    "cost": "150000",
    "qualityScore": 95,
    "photoHashList": ["sha256:photo1", "sha256:photo2"]
  }
}
```

### GET /vehicles/:vin/history

차량의 전체 시공 이력을 조회합니다.

**Parameters**
- `vin` (path): 차량 VIN

**Response** (200 OK)
```json
{
  "success": true,
  "vin": "WBADT43452G808850",
  "count": 3,
  "records": [
    {
      "recordId": "vehicle-xxx",
      "installerId": "installer-789",
      "installedAt": 1717929600000,
      "qualityScore": 95
    }
  ]
}
```

---

## 💰 Data Marketplace API

### POST /marketplace/list

사용자 데이터를 판매용으로 등록합니다.

**Request**
```json
{
  "ownerUserId": "user@example.com",
  "dataInfo": {
    "dataType": "emotion",
    "dataHash": "sha256:user-emotion-data-hash",
    "price": "9999"
  }
}
```

**Data Types**
- `emotion`: 감정 분석 데이터 (Aivora)
- `preference`: 사용자 선호도 (Luminaic)
- `behavior`: 행동 데이터 (전체)

**Response** (201 Created)
```json
{
  "success": true,
  "message": "Data listing created on blockchain marketplace",
  "item": {
    "itemId": "market-550e8400-e29b-41d4-a716-446655440000",
    "ownerUserId": "user@example.com",
    "dataType": "emotion",
    "dataHash": "sha256:hash",
    "createdAt": 1717929600000,
    "price": "9999",
    "available": true
  }
}
```

### POST /marketplace/buy

데이터를 구매합니다.

**Request**
```json
{
  "itemId": "market-550e8400-e29b-41d4-a716-446655440000",
  "buyerId": "buyer@example.com",
  "transactionHash": "tx-blockchain-hash"
}
```

**Response** (200 OK)
```json
{
  "success": true,
  "message": "Data purchase recorded on blockchain",
  "item": {
    "itemId": "market-xxx",
    "ownerUserId": "user@example.com",
    "buyerId": "buyer@example.com",
    "available": false,
    "transactionHash": "tx-blockchain-hash",
    "transactionTime": 1717929602000
  }
}
```

### GET /marketplace/listings

판매 가능한 데이터 목록을 조회합니다.

**Query Parameters**
- `dataType` (optional): 필터링할 데이터 타입
- `minPrice` (optional): 최소 가격 (센트)
- `maxPrice` (optional): 최대 가격 (센트)

**Response** (200 OK)
```json
{
  "success": true,
  "count": 15,
  "items": [
    {
      "itemId": "market-xxx",
      "dataType": "emotion",
      "price": "9999",
      "available": true,
      "createdAt": 1717929600000
    }
  ]
}
```

---

## 📊 감사 & 모니터링 API

### GET /transactions/history

블록체인 거래 이력을 조회합니다.

**Query Parameters**
- `limit` (optional, default: 100): 반환할 최대 거래 수

**Response** (200 OK)
```json
{
  "success": true,
  "count": 100,
  "transactions": [
    {
      "type": "emotion_record",
      "timestamp": 1717929600000,
      "record": { ... }
    },
    {
      "type": "recommendation_record",
      "timestamp": 1717929601000,
      "record": { ... }
    }
  ]
}
```

### GET /health

블록체인 네트워크 상태를 확인합니다.

**Response** (200 OK)
```json
{
  "status": "healthy",
  "network": "lars-blockchain-network",
  "channels": [
    "ls-emotion",
    "ls-recommendation",
    "ls-vehicle",
    "ls-marketplace"
  ],
  "peers": ["peer0.org1.lars.local"],
  "orderer": "orderer.lars.local:7050",
  "timestamp": "2026-06-09T12:00:00Z",
  "ledgerStats": {
    "totalRecords": 45678,
    "totalTransactions": 89234
  }
}
```

---

## ❌ 에러 응답

### 400 Bad Request
```json
{
  "error": "userId and emotionData are required"
}
```

### 401 Unauthorized
```json
{
  "error": "Invalid or missing API key"
}
```

### 404 Not Found
```json
{
  "error": "Record not found"
}
```

### 500 Internal Server Error
```json
{
  "error": "Blockchain network error: [details]"
}
```

---

## 🔄 SDK 예제

### JavaScript/Node.js
```javascript
const axios = require('axios');

const blockchainAPI = axios.create({
  baseURL: 'https://api.lars-technologies.com/blockchain',
  headers: {
    'X-API-Key': process.env.LARS_INTERNAL_API_KEY,
    'Content-Type': 'application/json'
  }
});

// Aivora: 감정 기록
async function recordEmotion(userId, emotionData) {
  const response = await blockchainAPI.post('/emotions/record', {
    userId,
    emotionData
  });
  return response.data;
}

// Luminaic: 추천 기록
async function recordRecommendation(userId, recommendationData) {
  const response = await blockchainAPI.post('/recommendations/record', {
    userId,
    recommendationData
  });
  return response.data;
}
```

### Swift (iOS)
```swift
import Foundation

class BlockchainClient {
    let baseURL = URL(string: "https://api.lars-technologies.com/blockchain")!
    let apiKey = Bundle.main.object(forInfoDictionaryKey: "LARS_INTERNAL_API_KEY") as? String ?? ""

    func recordEmotion(userId: String, emotionData: [String: Any]) async throws {
        var request = URLRequest(url: baseURL.appendingPathComponent("emotions/record"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")

        let body: [String: Any] = ["userId": userId, "emotionData": emotionData]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, _) = try await URLSession.shared.data(for: request)
        // Handle response
    }
}
```

---

## 📈 Rate Limiting

- **Request Limit**: 1000 requests/minute/API key
- **Burst Limit**: 100 requests/10 seconds
- **Response Headers**:
  - `X-RateLimit-Limit`: 1000
  - `X-RateLimit-Remaining`: 999
  - `X-RateLimit-Reset`: Unix timestamp

---

## 🔐 보안 권장사항

1. **API 키 관리**
   - 환경 변수로 관리 (절대 코드에 하드코딩 금지)
   - 정기적으로 키 로테이션

2. **전송 보안**
   - HTTPS만 사용 (HTTP 금지)
   - TLS 1.2 이상

3. **데이터 무결성**
   - 모든 감정/추천 데이터는 SHA256으로 해싱
   - 블록체인에는 해시만 저장

4. **감사**
   - 모든 거래는 타임스탬프와 함께 기록
   - 규제 준수: GDPR, 개인정보보호법

---

**마지막 업데이트**: 2026-06-09  
**버전**: 1.0.0  
**담당자**: Cloud Architecture Team
