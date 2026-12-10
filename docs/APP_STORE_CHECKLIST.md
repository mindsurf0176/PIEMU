# PIEMU App Store 제출 체크리스트

PIEMU는 무료로 다운로드할 수 있는 iPhone/iPad용 듀얼 스크린 에뮬레이터입니다. Pro는 기본 게임 플레이와 별도로 제공하는 StoreKit 2 비소모성 1회 구매입니다.

## 1. Apple Developer 및 서명

- [ ] Certificates, Identifiers & Profiles에서 Explicit App ID `com.minseo.piemu`를 등록하거나 기존 등록을 확인한다.
- [ ] App ID의 **Increased Memory Limit**을 활성화하고, 배포 프로파일과 서명된 앱의 `com.apple.developer.kernel.increased-memory-limit` 값을 확인한다.
- [ ] App ID가 **In-App Purchase**를 지원하는지 확인한다. Xcode의 배포 대상에도 해당 capability를 확인하고, 앱 ID와 App Store Connect 레코드의 Bundle ID가 일치하는지 확인한다.
- [ ] iCloud 세이브 백업을 출시할 때만 **iCloud** capability와 백업 방식에 필요한 컨테이너 및 권한을 구성한다. 서명된 빌드에서 컨테이너 접근과 계정 미로그인 시 동작을 확인한다.
- [ ] App Store용 코어로 일반 Release Archive를 생성한다. 서명, 기기 지원, 메모리 제한 권한, 개인정보 매니페스트, 라이선스 리소스와 데모 게임이 아카이브에 포함됐는지 확인하고 Organizer에서 검증한다.

[iOS 지원 capability](https://developer.apple.com/help/account/reference/supported-capabilities-ios/) · [Increased Memory Limit](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.kernel.increased-memory-limit)

## 2. App Store Connect

1. `com.minseo.piemu` 앱 레코드를 생성하거나 확인하고 앱 자체의 가격은 무료로 설정한다. 유료 앱 계약, 세금 및 은행 정보의 상태를 확인한다.
2. **Monetization › In-App Purchases**에서 **Non-Consumable** 상품을 만든다. 참조 이름과 표시 이름은 `PIEMU Pro`, 상품 ID는 `com.minseo.piemu.pro`로 설정한다. 한국어와 영어 설명에는 제출 빌드에서 사용할 수 있는 기능과 1회 결제임을 명시한다.
3. 미국 **$2.99**, 한국 **₩4,400**을 목표 가격으로 설정하고 각 스토어의 가격과 판매 상태를 확인한다. 실제 구매 화면에는 StoreKit이 반환한 가격을 사용한다. 심사 노트와 해당 빌드의 Pro 구매 화면 스크린샷을 등록한다.
4. 앱 설명, iPhone/iPad 스크린샷, 연령 등급, 심사 연락처와 수출 규정 답변을 등록한다. 앱에서 사용 가능한 기능과 포함된 콘텐츠를 기준으로 작성한다.
5. [개인정보 처리방침](PRIVACY_POLICY.md)과 [지원 페이지](SUPPORT.md)의 이메일 및 소스 링크 자리표시자를 실제 값으로 교체한다. 공개 HTTPS URL에서 로그인 없이 열리는지 확인하고 App Store Connect와 앱 안에 링크를 제공한다. 네트워크, 채팅, iCloud 및 외부 서비스가 실제로 처리하는 데이터를 확인한 뒤 App Privacy 응답을 입력한다.
6. 첫 Pro 상품을 테스트한 앱 버전에 첨부하고 앱과 동시에 심사에 제출한다.

[IAP 구성](https://developer.apple.com/help/app-store-connect/configure-in-app-purchase-settings/overview-for-configuring-in-app-purchases/) · [스토어별 가격 설정](https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/set-a-price-for-an-in-app-purchase/) · [IAP 제출](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-in-app-purchase)

## 3. 심사 노트 및 데모 홈브류

- [ ] 심사 노트에 로컬 가져오기 방식, 설치되는 형식, 합법적으로 배포하는 기본 홈브류 목록과 출처, 무료 게임 플레이, 일반 iOS 환경에서 동작하는 App Store 코어, Pro 진입 경로 및 구매 복원을 설명한다.
- [ ] 심사 빌드의 기능을 기준으로 Guideline 4.7.1–4.7.5의 적용 범위를 확인한다. 외부 배포 콘텐츠를 제공하는 경우 콘텐츠 목록과 유니버설 링크, 연령 제한, 콘텐츠 신고 및 차단, 데이터 공유 동의와 네이티브 API 사용 조건을 점검한다. 기존 멀티플레이의 방 이름과 채팅이 있다면 Guideline 1.2의 신고, 차단, 필터, 연락 수단 요건도 별도로 확인한다.
- [ ] Guideline 4.10에 따라 iCloud 저장소 자체에 요금을 부과할 수 없으므로 iCloud 백업의 제공 방식과 Pro가 판매하는 앱 자체의 기능을 심사 전에 검토한다. 출시 빌드에서 이 기능을 유료로 제공할 수 없다면 상품 설명과 Pro 화면도 실제 제공 범위에 맞춘다.
- [ ] 내장 데모의 저작권 및 배포 조건을 `App/Bundled/catalog.json`과 `App/Bundled/licenses/`에서 확인한다. App Store 스크린샷과 심사용 파일은 배포 권한이 있는 콘텐츠만 사용한다.

[App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)

### App Review Notes에 넣을 영문 테스트 절차

심사 빌드에서 아래 경로를 직접 확인하고, Pro 진입점이나 데모 구성이 달라지면 문구를 고친다.

> 1. Launch PIEMU and open the Games tab (게임). Under Bundled Homebrew Games (기본 탑재 홈브류 게임), select 2048 and start playing with the on-screen directional pad. No account, separately downloaded game file, or purchase is required for this demo.
> 2. Return to Games, open StarCruiser7, and rotate your device to check the dual-screen layout. Bundled homebrew details include attribution and source information.
> 3. Open Settings (설정) and select PIEMU Pro. Buy the non-consumable product `com.minseo.piemu.pro` in the review environment to activate Pro. Tap Restore Purchases (구매 복원) to verify recovery with the same Apple Account.
> 4. Imported titles are supplied by the user as decrypted files. To verify import, use the Games tab’s Files picker with a separately authorized `.3dsx` test file.

## 4. GPL 릴리스 및 공지

- [ ] 배포 바이너리와 정확히 같은 소스 리비전에 공개 태그를 달고, 앱 및 수정된 코어의 완전한 Corresponding Source를 추가 비용 없이 제공한다. 코어와 라이브러리 리비전, 서브모듈, 패치, 관련 인터페이스 정의 및 빌드·설치 제어 스크립트를 함께 제공한다. 업스트림 링크만으로 대응 소스가 보존되지 않으면 소스 아카이브도 보관한다.
- [ ] `LICENSE.txt`, 저작권 고지, 변경 고지 및 `THIRD_PARTY_NOTICES.md`의 출처를 검토한다. 내장 홈브류의 소스 및 에셋 라이선스도 릴리스에 적용한다. 앱, 지원 문서 및 공개 릴리스의 PIEMU 소스 링크가 동일한 배포 버전으로 연결되는지 확인한다.
- [ ] GPLv3 6조의 배포 및 해당되는 설치 정보 요건과 10조의 추가 제한 금지를 App Store 배포 조건 및 서명 방식과 함께 검토한다. 공개 저장소를 제공하는 것만으로 배포 조건이 충족된다고 가정하지 않는다. 필요한 권리 및 배포 조건을 확인한 뒤 제출한다.

[GNU GPLv3 전문](https://www.gnu.org/licenses/gpl-3.0.html)

## 5. StoreKit 로컬 테스트와 TestFlight

1. 앱 시작 시 `StoreManager.shared`가 초기화되는지, Settings에서 Pro 화면을 열 수 있는지, 실제 다섯 가지 유료 기능이 권한을 따르는지 확인한다. 상품 설명과 화면에 나오는 기능은 서명된 출시 빌드에서 제공하는 범위와 일치해야 한다.
2. 로컬 테스트는 Xcode에서 **Edit Scheme › Run › Options › StoreKit Configuration**에 `App/Resources/PIEMU.storekit`을 지정한다. Xcode 로컬 파일의 상품당 테스트 가격은 한 값이므로 커밋된 미국 설정은 `USA` / `en_US` / `2.99`로 테스트한다. 한국 가격을 모의 테스트할 때는 설정 파일의 테스트용 복사본을 만들어 storefront와 locale을 `KOR` / `ko_KR`, 가격을 `4400`으로 바꾼 뒤 한국 가격과 상품 설명을 확인한다. 실제 스토어별 가격은 App Store Connect에서 설정한다.
3. **Debug › StoreKit › Manage Transactions**에서 구매를 삭제해 반복 테스트하거나 보류 승인 및 환불을 재현한다. Sandbox/TestFlight에서는 로컬 설정에 의존하지 않고 App Store Connect 상품과 storefront의 가격, 구매 및 복원을 검증한다.
4. 서명된 TestFlight 빌드에서 아래 표의 기기별 결과와 빌드 번호, OS, 스토어, 재현 단계 및 실패 로그를 기록한다. 통과한 정확한 빌드를 심사 대상으로 지정한다.

[Xcode StoreKit 테스트 설정](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode) · [Sandbox와 Xcode 테스트](https://developer.apple.com/documentation/storekit/testing-at-all-stages-of-development-with-xcode-and-the-sandbox)

| 검증 | iPhone 실기기 | iPad 실기기 | 통과 기준 |
| --- | --- | --- | --- |
| 신규 설치, 비구매, 오프라인 실행 | 최소 지원 OS와 최신 OS | 최소 지원 OS와 최신 OS | 기본 데모와 직접 가져온 테스트 파일이 Pro 없이 실행된다. |
| 화면과 조작 | 세로/가로, 작은 화면, 화면 터치 및 게임패드 | 세로/가로, 큰 화면, 화면 터치 및 게임패드 | 듀얼 화면과 컨트롤이 사용 가능하고 게임패드를 다시 연결할 수 있다. |
| 가격과 Pro 화면 | 한국어·한국 스토어 | 영어·미국 스토어 | 스토어 가격이 맞고 구독 없음, 복원 및 오류 메시지를 확인할 수 있다. |
| 구매 및 취소 | 신규 구매, 사용자 취소 | 신규 구매, 사용자 취소 | 검증된 경우에만 Pro가 열리며 취소 후 기본 게임과 재시도가 가능하다. |
| 보류, 환불, 재실행 | 보류 승인 후 재실행, 환불 확인 | 보류 승인 후 재실행, 환불 확인 | 승인 완료가 반영되고 환불이 StoreKit에 반영되면 Pro 권한이 해제된다. |
| 구매 복원 | 재설치 후 동일 계정, 구매 이력 없는 계정 | iPhone과 동일 계정, 구매 이력 없는 계정 | 동일 계정의 권한을 복원하고 구매 이력이 없으면 안내를 표시한다. |
| 파일과 권한 | 내보내기, 권한 허용·거부 | 백업 복원, 권한 허용·거부 | 세이브 복원 후 게임이 열리고, 권한 거부가 일반 플레이를 차단하지 않는다. 출시 시 ZIP과 iCloud도 검증한다. |
