// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License.
import com.azure.cosmos.CosmosClient;
import com.azure.cosmos.models.CosmosContainerResponse;
import com.azure.cosmos.models.CosmosDatabaseResponse;
import com.azure.spring.cloud.autoconfigure.implementation.context.AzureGlobalPropertiesAutoConfiguration;
import com.azure.spring.cloud.autoconfigure.implementation.cosmos.AzureCosmosAutoConfiguration;
import org.junit.BeforeClass;
import org.junit.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.runner.RunWith;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.ImportAutoConfiguration;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.test.context.junit4.SpringRunner;
import org.testcontainers.containers.CosmosDBEmulatorContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.utility.DockerImageName;

import java.io.File;
import java.net.SocketTimeoutException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyStore;
import java.time.Duration;
import java.util.function.Supplier;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest(classes = CosmosTestcontainersTest.class)
@Testcontainers
@RunWith(SpringRunner.class)
@ImportAutoConfiguration(classes = { AzureGlobalPropertiesAutoConfiguration.class, AzureCosmosAutoConfiguration.class})
public class CosmosTestcontainersTest {

    private static final Logger LOGGER = LoggerFactory.getLogger(CosmosTestcontainersTest.class);

    @TempDir
    private static File tempFolder;

    @Autowired
    private CosmosClient client;

    @Container
    @ServiceConnection
    static CosmosDBEmulatorContainer cosmos = new CosmosDBEmulatorContainer(
        DockerImageName.parse("mcr.microsoft.com/cosmosdb/linux/azure-cosmos-emulator:latest"));

    @BeforeClass
    public static void setup() throws InterruptedException {
        cosmos.start();
        Path keyStoreFile = new File(tempFolder, "azure-cosmos-emulator.keystore").toPath();
        KeyStore keyStore = downloadEmulatorKeyStore(cosmos::buildNewKeyStore);
        try {
            keyStore.store(Files.newOutputStream(keyStoreFile.toFile().toPath()), cosmos.getEmulatorKey().toCharArray());
        } catch (Exception e) {
            throw new RuntimeException(e);
        }

        System.setProperty("javax.net.ssl.trustStore", keyStoreFile.toString());
        System.setProperty("javax.net.ssl.trustStorePassword", cosmos.getEmulatorKey());
        System.setProperty("javax.net.ssl.trustStoreType", "PKCS12");
    }

    static KeyStore downloadEmulatorKeyStore(Supplier<KeyStore> download) throws InterruptedException {
        int maxAttempts = 3;
        Duration retryDelay = Duration.ofMillis(500);
        Duration retryBudget = Duration.ofSeconds(30);
        long start = System.nanoTime();

        for (int attempt = 1; ; attempt++) {
            try {
                KeyStore keyStore = download.get();
                LOGGER.info("Downloaded Cosmos Emulator certificate in {} ms",
                    Duration.ofNanos(System.nanoTime() - start).toMillis());
                return keyStore;
            } catch (IllegalStateException failure) {
                Duration elapsed = Duration.ofNanos(System.nanoTime() - start);
                if (!(failure.getCause() instanceof SocketTimeoutException)
                    || attempt >= maxAttempts || elapsed.plus(retryDelay).compareTo(retryBudget) >= 0) {
                    throw failure;
                }
                Thread.sleep(retryDelay.toMillis());
                if (System.nanoTime() - start >= retryBudget.toNanos()) {
                    throw failure;
                }
                LOGGER.warn("Retrying Cosmos Emulator certificate download after a socket timeout ({} ms elapsed)",
                    Duration.ofNanos(System.nanoTime() - start).toMillis());
            }
        }
    }

    @Test
    public void test() {
        CosmosDatabaseResponse databaseResponse = client.createDatabaseIfNotExists("Azure");
        assertThat(databaseResponse.getStatusCode()).isEqualTo(201);
        CosmosContainerResponse containerResponse = client
            .getDatabase("Azure")
            .createContainerIfNotExists("ServiceContainer", "/name");
        assertThat(containerResponse.getStatusCode()).isEqualTo(201);
    }

}
