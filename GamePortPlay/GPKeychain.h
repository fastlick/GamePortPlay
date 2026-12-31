#pragma once
#import <Foundation/Foundation.h>
#import <Security/Security.h>

static NSDictionary *GPKeyQuery(void) {
    return @{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
             (__bridge id)kSecAttrService:@"com.fastlick.gameport.play.identity.v1",
             (__bridge id)kSecAttrAccount:NSBundle.mainBundle.bundleIdentifier ?: @"GamePortPlay"};
}

static NSDictionary *GPReadIdentity(void) {
    NSMutableDictionary *query=[GPKeyQuery() mutableCopy];
    query[(__bridge id)kSecReturnData]=@YES;
    CFTypeRef value=NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query,&value)!=errSecSuccess) return nil;
    NSData *data=CFBridgingRelease(value);
    id fields=[NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:nil];
    if (![fields isKindOfClass:NSDictionary.class] || ![fields[@"key"] isKindOfClass:NSData.class] ||
        ![fields[@"pass"] isKindOfClass:NSString.class]) return nil;
    return fields;
}
