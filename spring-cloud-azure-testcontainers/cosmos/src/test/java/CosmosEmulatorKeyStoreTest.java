// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License.
import org.junit.jupiter.api.Test;

import java.net.SocketTimeoutException;
import java.security.KeyStore;
import java.security.KeyStoreException;
import java.security.cert.CertificateException;
import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class CosmosEmulatorKeyStoreTest {

    @Test
    void retriesTransientCertificateDownloadTimeout() throws KeyStoreException {
        KeyStore expected = KeyStore.getInstance("PKCS12");
        AtomicInteger attempts = new AtomicInteger();

        KeyStore actual = CosmosTestcontainersTest.downloadEmulatorKeyStore(() -> {
            if (attempts.incrementAndGet() == 1) {
                throw new IllegalStateException(new SocketTimeoutException("read timed out"));
            }
            return expected;
        });

        assertThat(actual).isSameAs(expected);
        assertThat(attempts.get()).isEqualTo(2);
    }

    @Test
    void failsAfterRepeatedCertificateDownloadTimeouts() {
        AtomicInteger attempts = new AtomicInteger();

        assertThatThrownBy(() -> CosmosTestcontainersTest.downloadEmulatorKeyStore(() -> {
            attempts.incrementAndGet();
            throw new IllegalStateException(new SocketTimeoutException("read timed out"));
        })).hasRootCauseInstanceOf(SocketTimeoutException.class);
        assertThat(attempts.get()).isEqualTo(3);
    }

    @Test
    void failsWithoutRetryingInvalidCertificates() {
        AtomicInteger attempts = new AtomicInteger();
        IllegalStateException failure = new IllegalStateException(new CertificateException("invalid certificate"));

        assertThatThrownBy(() -> CosmosTestcontainersTest.downloadEmulatorKeyStore(() -> {
            attempts.incrementAndGet();
            throw failure;
        })).isSameAs(failure);
        assertThat(attempts.get()).isEqualTo(1);
    }
}
