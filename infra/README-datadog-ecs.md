# Blockchain Datadog on ECS

이 프로젝트는 ECS `FARGATE` 또는 `EC2` 배포 스크립트에 Datadog Agent 사이드카를 붙여 `orderer` 와 `peer` 를 개별 서비스로 모니터링한다.

## 모니터링 서비스명

- `lars-blockchain-orderer`
- `lars-blockchain-peer`

## 필수 환경변수

```bash
export DD_API_KEY_SECRET_ARN=arn:aws:secretsmanager:ap-northeast-2:<account-id>:secret:datadog/api-key
export LAUNCH_TYPE=FARGATE
export DD_SITE=datadoghq.com
export DD_ENV=production
export DD_VERSION=latest
```

## 배포

```bash
cd /Users/larsinc./Documents/LARS/blockchain
bash infra/deploy.sh
```

## 주의

- 이 스크립트는 `orderer` 와 `peer` 태스크 정의에 Datadog Agent를 넣는다.
- `LAUNCH_TYPE=EC2` 이면 Datadog Workload Protection용 capability 와 `/sys/kernel/debug` host mount를 추가한다.
- 현재 `REST API` 는 `lars-cloud` 이미지를 재사용해 푸시만 하고 ECS 서비스 생성까지는 하지 않는다.
- Datadog에서 프로젝트를 명확히 나누려면 `DD_SERVICE` 값을 임의로 바꾸지 않는 것이 좋다.
