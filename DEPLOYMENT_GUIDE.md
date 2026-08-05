# LARS Blockchain Network — 배포 가이드

## 📋 개요

LARS Blockchain Network는 **Hyperledger Fabric**을 기반으로 다음 기능을 제공합니다:

- **Aivora**: 감정 분석 기록 및 검증
- **Luminaic**: 추천 이력 및 사용자 피드백
- **Rekora**: 차량 시공 기록 및 이력 추적
- **Data Marketplace**: 사용자 데이터 판매/구매 거래

---

## 🚀 로컬 개발 환경 셋업

### 1. 사전 요구사항

```bash
# Docker 설치 (Docker Desktop 권장)
# Docker Compose 설치 (v3.8 이상)
# Go 1.21+ (Chaincode 개발용)
# Node.js 20+ (REST API 서버)
```

### 2. Fabric 네트워크 시작

```bash
cd /Users/larsinc./Documents/LARS/blockchain

# Docker 이미지 다운로드 (처음 한 번만)
docker pull hyperledger/fabric-ca:latest
docker pull hyperledger/fabric-orderer:latest
docker pull hyperledger/fabric-peer:latest
docker pull hyperledger/fabric-tools:latest

# 네트워크 시작
docker-compose -f docker-compose.yml up -d

# 네트워크 상태 확인
docker-compose -f docker-compose.yml logs -f
```

### 3. Chaincode 빌드 및 설치

```bash
# 1. Genesis block 생성
docker-compose -f docker-compose.yml exec cli \
  configtxgen -profile OneOrgOrdererGenesis \
  -channelID orderer-system-channel \
  -outputBlock /var/hyperledger/orderer/orderer.genesis.block

# 2. Chaincode 빌드
cd chaincode
go mod download
go mod tidy

# 3. Chaincode 패키징
peer lifecycle chaincode package lars.tar.gz \
  --path /Users/larsinc./Documents/LARS/blockchain/chaincode \
  --lang golang \
  --label lars_1.0

# 4. Chaincode 설치
peer lifecycle chaincode install lars.tar.gz

# 5. Chaincode 승인
peer lifecycle chaincode approveformyorg \
  --tls \
  --cafile /opt/fabric-ca-tls/ca.crt \
  --channelID lars-network \
  --name lars \
  --version 1.0 \
  --init-required \
  --sequence 1

# 6. Chaincode 커밋
peer lifecycle chaincode commit \
  --tls \
  --cafile /opt/fabric-ca-tls/ca.crt \
  --channelID lars-network \
  --name lars \
  --version 1.0 \
  --sequence 1
```

---

## 🔗 REST API 서버 (lars-cloud 통합)

### 설치

```bash
cd /Users/larsinc./Documents/LARS/lars-cloud

# 의존성 설치
npm install

# 환경 변수 설정
export PORT=9000
export NODE_ENV=development
export LARS_INTERNAL_API_KEY=your-internal-key

# 서버 시작
npm run dev
```

### 테스트

```bash
# 블록체인 헬스 체크
curl http://localhost:9000/blockchain/health

# Aivora: 감정 기록
curl -X POST http://localhost:9000/blockchain/emotions/record \
  -H "Content-Type: application/json" \
  -H "X-API-Key: your-internal-key" \
  -d '{
    "userId": "user-123",
    "emotionData": {
      "emotion": "happy",
      "intensity": 0.85,
      "source": "text",
      "keywords": ["success", "progress"]
    }
  }'

# Luminaic: 추천 기록
curl -X POST http://localhost:9000/blockchain/recommendations/record \
  -H "Content-Type: application/json" \
  -H "X-API-Key: your-internal-key" \
  -d '{
    "userId": "user-123",
    "recommendationData": {
      "itemId": "movie-456",
      "itemType": "movie",
      "factors": {
        "AREA": 0.9,
        "DIFFICULTY": 0.7
      }
    }
  }'

# Rekora: 차량 설치 기록
curl -X POST http://localhost:9000/blockchain/vehicles/installation \
  -H "Content-Type: application/json" \
  -H "X-API-Key: your-internal-key" \
  -d '{
    "vin": "WBADT43452G808850",
    "installationData": {
      "filmSpec": {
        "type": "PPF",
        "color": "clear"
      },
      "installerId": "installer-789",
      "cost": "150000",
      "qualityScore": 95
    }
  }'

# Marketplace: 데이터 판매 등록
curl -X POST http://localhost:9000/blockchain/marketplace/list \
  -H "Content-Type: application/json" \
  -H "X-API-Key: your-internal-key" \
  -d '{
    "ownerUserId": "user-123",
    "dataInfo": {
      "dataType": "emotion",
      "dataHash": "sha256-hash-here",
      "price": "9999"
    }
  }'

# Marketplace: 데이터 구매
curl -X POST http://localhost:9000/blockchain/marketplace/buy \
  -H "Content-Type: application/json" \
  -H "X-API-Key: your-internal-key" \
  -d '{
    "itemId": "market-item-123",
    "buyerId": "buyer-456"
  }'
```

---

## 📱 iOS 클라이언트 통합

### Aivora: 감정 기록 저장

```swift
import Foundation

extension EmotionResponseView {
    func saveToBlockchain(emotion: EmotionResult, userId: String) async {
        do {
            try await LARSEcosystemService.shared.recordEmotionToBlockchain(
                emotionResult: emotion,
                userId: userId
            )
            LuminaicLogger.audit("Emotion saved to blockchain")
        } catch {
            print("Blockchain save failed: \(error.localizedDescription)")
        }
    }
}
```

### Aivora: 블록체인 감정 이력 조회

```swift
extension SettingsView {
    func loadBlockchainHistory(userId: String) async {
        do {
            let history = try await LARSEcosystemService.shared.getEmotionBlockchainHistory(
                userId: userId
            )
            print("Found \(history.count) blockchain records")
            for record in history {
                print("Record: \(record.recordId), Verified: \(record.verified)")
            }
        } catch {
            print("Failed to load history: \(error.localizedDescription)")
        }
    }
}
```

### Luminaic: 추천 기록 저장

```swift
extension LuminaicRootView {
    func recordRecommendationOnBlockchain(
        candidate: DesignCandidate,
        itemId: String,
        factors: [String: Double]
    ) async {
        do {
            let recommendationData: [String: Any] = [
                "itemId": itemId,
                "itemType": "vehicle",
                "factors": factors
            ]
            
            // 서버에 추천 기록 저장
            // (구현은 LuminaicEngine.swift에서 처리)
        } catch {
            print("Failed to record recommendation: \(error.localizedDescription)")
        }
    }
}
```

---

## ☁️ AWS 프로덕션 배포

### CloudFormation 템플릿 (근시일 제공)

```yaml
# /Users/larsinc./Documents/LARS/blockchain/infra/fabric-ecs.yaml
# Hyperledger Fabric를 ECS Fargate에 배포하는 CloudFormation 템플릿
# - Orderer, Peer, CA, CouchDB 서비스
# - ALB + Auto Scaling
# - VPC + 보안 그룹
# - RDS 연동 (옵션)
```

### 배포 명령어

```bash
cd /Users/larsinc./Documents/LARS/blockchain/infra

# 스택 생성
aws cloudformation create-stack \
  --stack-name lars-blockchain-network \
  --template-body file://fabric-ecs.yaml \
  --parameters ParameterKey=Environment,ParameterValue=production \
  --region ap-northeast-2

# 스택 상태 확인
aws cloudformation describe-stacks \
  --stack-name lars-blockchain-network \
  --region ap-northeast-2
```

---

## 🔐 보안

### API 키 관리

```bash
# LARS_INTERNAL_API_KEY 설정 (환경 변수)
export LARS_INTERNAL_API_KEY=$(openssl rand -base64 32)

# .env 파일에 저장 (프로덕션은 AWS Secrets Manager 사용)
echo "LARS_INTERNAL_API_KEY=$LARS_INTERNAL_API_KEY" >> .env.production
```

### TLS 인증서 생성

```bash
# 자체 서명 인증서 (개발용)
openssl req -x509 -newkey rsa:4096 \
  -keyout /Users/larsinc./Documents/LARS/blockchain/config/key.pem \
  -out /Users/larsinc./Documents/LARS/blockchain/config/cert.pem \
  -days 365 -nodes
```

---

## 📊 모니터링

### Datadog 통합 (선택사항)

```javascript
// lars-cloud/src/server.js
import tracer from 'dd-trace';

tracer.init({
  service: 'lars-blockchain-api',
  env: process.env.NODE_ENV,
  version: '1.0.0',
});

// 블록체인 메트릭
tracer.gauge('blockchain.emotion.records', recordCount);
tracer.gauge('blockchain.transactions.pending', pendingCount);
```

### 대시보드 설정

```
Datadog 대시보드:
- 블록체인 거래량 (TPS)
- 오류율
- API 응답 시간
- Ledger 크기
```

---

## 🐛 문제 해결

### 문제: Chaincode 설치 실패

```bash
# 원인: Go mod 문제
# 해결:
cd /Users/larsinc./Documents/LARS/blockchain/chaincode
go mod tidy
go mod download
go build -v
```

### 문제: API 응답 시간 초과

```bash
# 원인: Fabric 네트워크 응답 지연
# 해결: Request timeout 증가
curl --max-time 30 http://localhost:9000/blockchain/emotions/user-123
```

### 문제: 거래 실패 (MVCC 충돌)

```bash
# 원인: 동시 거래 충돌
# 해결: 재시도 로직 추가 (Lars Cloud SDK 자동 처리)
```

---

## 📈 성능 최적화

### 배치 작업

```bash
# 대량 감정 기록 저장 (배치)
curl -X POST http://localhost:9000/blockchain/emotions/batch \
  -H "Content-Type: application/json" \
  -d @batch_emotions.json
```

### 캐싱

```javascript
// Redis 캐시 설정 (선택)
const cacheKey = `emotion:${userId}`;
const cached = await redis.get(cacheKey);
if (cached) return JSON.parse(cached);
```

---

## 📚 추가 자료

- [Hyperledger Fabric 공식 문서](https://hyperledger-fabric.readthedocs.io/)
- [Chaincode 개발 가이드](https://hyperledger-fabric.readthedocs.io/en/latest/chaincode.html)
- [LARS API 문서](../lars-cloud/)

---

## ✅ 체크리스트

- [ ] 로컬 환경에서 `docker-compose up` 성공
- [ ] Chaincode 설치 및 커밋 완료
- [ ] REST API 테스트 통과 (curl 명령어)
- [ ] Aivora 클라이언트 통합 테스트
- [ ] Luminaic 클라이언트 통합 테스트
- [ ] Rekora 클라이언트 통합 테스트
- [ ] Datadog 모니터링 설정 완료
- [ ] AWS 배포 준비 완료
- [ ] 보안 감사 완료
- [ ] 팀 교육 완료

---

**담당**: Cloud Architecture Team  
**최종 업데이트**: 2026-06-09  
**상태**: 배포 준비 완료 ✅
