// Appended to CodeSigner.m. Use the existing identity parser and system bundle signer.
NSString *GPSealCopy(NSURL *app, NSData *key, NSString *password, NSDictionary<NSString *,NSData *> *rights) {
    NSError *error=nil;
    LCCertWrapper *cert=[LCCertWrapper certificateWithPKCS12Data:key password:password error:&error];
    if (!cert || ![cert checkValidityWithError:&error])
        return error.localizedDescription ?: @"Không xác minh được chứng chỉ. Kiểm tra mạng và hạn dùng.";
    SecIdentityRef ref=copyPKCS12Identity(key,password,&error);
    if (!ref) return @"Không mở được khóa riêng.";
    id identity=CFBridgingRelease(ref);
    NSFileManager *fm=NSFileManager.defaultManager;
    NSMutableArray<NSURL *> *targets=[NSMutableArray array];
    NSDirectoryEnumerator *all=[fm enumeratorAtURL:app includingPropertiesForKeys:nil options:0 errorHandler:nil];
    for (NSURL *child in all) {
        if ([@[@"dylib",@"framework",@"appex"] containsObject:child.pathExtension.lowercaseString]) {
            [targets insertObject:child atIndex:0];
        }
    }
    [targets addObject:app];
    for (NSURL *url in targets) {
        @autoreleasepool {
            BOOL dylib=[url.pathExtension isEqualToString:@"dylib"];
            NSDictionary *plist=dylib ? nil : [NSDictionary dictionaryWithContentsOfURL:[url URLByAppendingPathComponent:@"Info.plist"]];
            NSString *identifier=dylib ? url.lastPathComponent : plist[@"CFBundleIdentifier"];
            if (!identifier.length) return [@"Thiếu Bundle ID • " stringByAppendingString:url.lastPathComponent];
            NSMutableDictionary *params=[@{(__bridge id)kSecCodeSignerIdentity:identity,
                                            (__bridge id)kSecCodeSignerIdentifier:identifier} mutableCopy];
            if ([url.pathExtension isEqualToString:@"appex"] || [url isEqual:app]) {
                NSData *xml=rights[identifier];
                if (!xml.length) return @"Thiếu quyền ký cho gói.";
                uint32_t h[]={OSSwapHostToBigInt32(0xFADE7171),OSSwapHostToBigInt32((uint32_t)(8+xml.length))};
                NSMutableData *blob=[NSMutableData dataWithBytes:h length:sizeof(h)];
                [blob appendData:xml];
                params[(__bridge id)kSecCodeSignerEntitlements]=blob;
            }
            error=applySignature(url,params);
            if (error) return [NSString stringWithFormat:@"%@ • %@",identifier,error.localizedDescription];
            if (!dylib && ![fm fileExistsAtPath:[url URLByAppendingPathComponent:@"_CodeSignature/CodeResources"].path])
                return [@"Thiếu chữ ký tài nguyên • " stringByAppendingString:identifier];
        }
    }
    return nil;
}
